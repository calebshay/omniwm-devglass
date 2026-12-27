#!/usr/bin/env python3
"""OmniWM provider: Time Machine status from tmutil and the Time Machine preferences (no GUI needed).

Polls `tmutil status -X` (every 3s while a backup runs, every 15s otherwise) and reads the latest snapshot date from
/Library/Preferences/com.apple.TimeMachine.plist (world-readable; it keeps working while a network destination is
unmounted, which `tmutil latestbackup` does not). Publishes the shell var `timemachine_status`, read by widgets from
`ctx.data.vars`:

  timemachine_ep     {"port", "token"}  loopback endpoint for actions (POST, header X-TimeMachine-Token):
                       /start     tmutil startbackup        (Back Up Now)
                       /stop      tmutil stopbackup         (Stop Backing Up)
                       /browse    open the Time Machine app (Browse Time Machine Backups)
                       /settings  open System Settings > Time Machine
                     A failed action's message appears as "act" in timemachine_status until the next success.

  {"ts": epoch, "run": backup running, "stopping": stop requested, "phase": tmutil BackupPhase (only while running),
   "pct": 0..1 (absent when unknown), "bytes", "total": bytes copied / to copy, "eta": seconds remaining,
   "dest": name of the destination being backed up to, "last": epoch of the newest backup on any destination,
   "auto": automatic backups on, "dests": [{"n": name, "net": network destination, "last": epoch}], "err": message}

Protocol with OmniWM is JSON Lines on stdin/stdout; we only exit when stdin closes.
"""
import calendar
import json
import os
import plistlib
import select
import secrets
import shutil
import subprocess
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

BUSY_INTERVAL = 3.0
IDLE_INTERVAL = 15.0
PREFS_INTERVAL = 30.0
PREFS = "/Library/Preferences/com.apple.TimeMachine.plist"
TIME_MACHINE_APP = "/System/Applications/Time Machine.app"
SETTINGS_URL = "x-apple.systempreferences:com.apple.Time-Machine-Settings.extension"
VAR_MAX = 4000  # bytes; OmniWM rejects shell var values over 4096


def find_tool(name, extra=()):
    """PATH first, then the usual install spots; None when the tool is not installed."""
    found = shutil.which(name)
    if found:
        return found
    for folder in ("/usr/bin", "/opt/homebrew/bin", "/usr/local/bin", os.path.expanduser("~/.local/bin"), *extra):
        path = os.path.join(folder, name)
        if os.path.isfile(path) and os.access(path, os.X_OK):
            return path
    return None


OMNIWMCTL = find_tool("omniwmctl", ("/Applications/OmniWM.app/Contents/MacOS", os.path.expanduser("~/Applications/OmniWM.app/Contents/MacOS"))) or "omniwmctl"
TMUTIL = find_tool("tmutil")
OPEN = find_tool("open")
published = None
published_at = 0.0
lock = threading.Lock()
token = secrets.token_hex(12)
last_action_error = None
prefs_cache = {"at": 0.0, "value": None}


def log(*parts):
    print(*parts, file=sys.stderr, flush=True)


def run(argv, timeout):
    return subprocess.run(argv, capture_output=True, timeout=timeout, stdin=subprocess.DEVNULL)


def epoch(moment):
    """plistlib hands back naive UTC datetimes."""
    return calendar.timegm(moment.utctimetuple()) if moment else None


def read_prefs():
    """(auto, destinations, newest snapshot epoch). Cached; the file only changes when a backup finishes."""
    now = time.time()
    if prefs_cache["value"] is not None and now - prefs_cache["at"] < PREFS_INTERVAL:
        return prefs_cache["value"]
    try:
        with open(PREFS, "rb") as handle:
            data = plistlib.load(handle)
    except Exception as exc:  # noqa: BLE001
        log("reading Time Machine preferences failed:", exc)
        return prefs_cache["value"] or (None, [], None)
    dests = []
    for item in data.get("Destinations") or []:
        snapshots = [epoch(d) for d in item.get("SnapshotDates") or [] if hasattr(d, "utctimetuple")]
        dests.append({"n": str(item.get("LastKnownVolumeName") or "Backup disk")[:40], "id": item.get("DestinationID"),
                      "net": bool(item.get("NetworkURL")), "last": max(snapshots) if snapshots else None})
    newest = max((d["last"] for d in dests if d["last"]), default=None)
    value = (bool(data.get("AutoBackup")), dests, newest)
    prefs_cache.update(at=now, value=value)
    return value


def snapshot():
    if not TMUTIL:
        return {"err": "tmutil not found"}
    try:
        r = run([TMUTIL, "status", "-X"], 8)
        status = plistlib.loads(r.stdout) if r.stdout else {}
    except Exception as exc:  # noqa: BLE001
        return {"err": str(exc)[:120]}
    auto, dests, newest = read_prefs()
    out = {"run": bool(status.get("Running")), "auto": auto}
    if newest:
        out["last"] = newest
    out["dests"] = [{k: v for k, v in d.items() if k != "id" and v is not None} for d in dests]
    if out["run"]:
        out["phase"] = str(status.get("BackupPhase") or "")
        if status.get("Stopping"):
            out["stopping"] = True
        progress = status.get("Progress") or {}
        pct = progress.get("Percent", status.get("Percent"))
        if isinstance(pct, (int, float)) and pct >= 0:
            out["pct"] = round(min(pct, 1.0), 4)
        for key, name in (("bytes", "bytes"), ("totalBytes", "total")):
            if isinstance(progress.get(key), (int, float)) and progress[key] >= 0:
                out[name] = int(progress[key])
        if isinstance(progress.get("TimeRemaining"), (int, float)) and progress["TimeRemaining"] > 0:
            out["eta"] = int(progress["TimeRemaining"])
        ident = status.get("DestinationID")
        name = next((d["n"] for d in dests if d.get("id") == ident), None)
        if name:
            out["dest"] = name
    if last_action_error:
        out["act"] = last_action_error
    return out


def publish(value):
    global published, published_at
    value["ts"] = int(time.time())
    text = json.dumps(value, separators=(",", ":"), ensure_ascii=False)
    if len(text.encode()) > VAR_MAX:
        value["dests"] = value.get("dests", [])[:3]
        text = json.dumps(value, separators=(",", ":"), ensure_ascii=False)
    # Compare without the timestamp so an unchanged state does not rewrite the var every poll.
    stable = json.dumps({k: v for k, v in value.items() if k != "ts"}, sort_keys=True)
    # Unchanged status is not rewritten, except once a minute so the var heals if something else overwrote it.
    if stable == published and time.time() - published_at < 60:
        return
    try:
        r = run([OMNIWMCTL, "shell", "set", "timemachine_status", text], 10)
        if r.returncode != 0:
            log("shell set failed:", (r.stderr or r.stdout).decode(errors="replace").strip()[:120])
            return
        published = stable
        published_at = time.time()
    except Exception as exc:  # noqa: BLE001
        log("shell set failed:", exc)


def act(argv, timeout):
    """Run a command; remember its failure for the popout, republish right away."""
    global last_action_error
    try:
        r = run(argv, timeout)
        failed = r.returncode != 0
        message = ((r.stderr or r.stdout).decode(errors="replace").strip().splitlines() or ["failed"])[-1][:120]
    except subprocess.TimeoutExpired:
        failed, message = True, "timed out"
    except Exception as exc:  # noqa: BLE001
        failed, message = True, str(exc)[:120]
    with lock:
        last_action_error = message if failed else None
        publish(snapshot())
    return not failed


ACTIONS = {
    "/start": lambda: [TMUTIL, "startbackup"],
    "/stop": lambda: [TMUTIL, "stopbackup"],
    "/browse": lambda: [OPEN, TIME_MACHINE_APP],
    "/settings": lambda: [OPEN, SETTINGS_URL],
}


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def reply(self, code, body):
        raw = json.dumps(body).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def do_POST(self):
        self.close_connection = True
        if self.path not in ACTIONS or self.headers.get("X-TimeMachine-Token") != token:
            return self.reply(403, {"ok": False})
        argv = ACTIONS[self.path]()
        if argv[0] is None:
            return self.reply(500, {"ok": False, "msg": "tool not found"})
        ok = act(argv, 20)
        self.reply(200 if ok else 500, {"ok": ok})


def start_endpoint():
    server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    text = json.dumps({"port": server.server_address[1], "token": token}, separators=(",", ":"))
    try:
        run([OMNIWMCTL, "shell", "set", "timemachine_ep", text], 10)
    except Exception as exc:  # noqa: BLE001
        log("shell set failed:", exc)


def main():
    start_endpoint()
    next_poll = 0.0
    busy = False
    while True:
        if time.time() >= next_poll:
            with lock:
                state = snapshot()
                publish(state)
            busy = bool(state.get("run"))
            next_poll = time.time() + (BUSY_INTERVAL if busy else IDLE_INTERVAL)
        ready, _, _ = select.select([sys.stdin], [], [], 1.0)
        if ready and sys.stdin.readline() == "":
            return  # stdin closed: OmniWM is shutting us down


if __name__ == "__main__":
    try:
        main()
    except (KeyboardInterrupt, BrokenPipeError):
        pass
