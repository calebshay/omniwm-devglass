#!/usr/bin/env python3
"""OmniWM provider for the Focus widget.

Reads the active Focus and the list of Focus modes from ~/Library/DoNotDisturb/DB (needs Full Disk
Access for OmniWM, whose child process this is), and switches Focus by running the Shortcut named
"Focus: <mode name>" (or "Focus: Off") with the `shortcuts` CLI.

Data goes to the focus widget through shell vars (`omniwmctl shell set`): focus_state (modes, active,
which shortcuts exist, last message) and focus_ep (loopback port + token). The widget's popout calls
http://127.0.0.1:<port>/switch (POST, header X-Focus-Token) to switch. Protocol with OmniWM is JSON Lines
on stdin/stdout; we only need to exit when stdin closes.
"""
import json
import os
import plistlib
import secrets
import select
import shutil
import subprocess
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

def find_tool(name, extra=()):
    """PATH first, then the usual install spots; None when the tool is not installed."""
    found = shutil.which(name)
    if found:
        return found
    for folder in ("/opt/homebrew/bin", "/usr/local/bin", os.path.expanduser("~/.local/bin"), *extra):
        path = os.path.join(folder, name)
        if os.path.isfile(path) and os.access(path, os.X_OK):
            return path
    return None


OMNIWMCTL = find_tool("omniwmctl", ("/Applications/OmniWM.app/Contents/MacOS", os.path.expanduser("~/Applications/OmniWM.app/Contents/MacOS"))) or "omniwmctl"
SHORTCUTS = "/usr/bin/shortcuts"
DB = os.path.expanduser("~/Library/DoNotDisturb/DB")
POLL = 3.0
LIST_EVERY = 10.0
PREFIX = "Focus: "
CACHE = os.path.expanduser("~/Library/Caches/omniwm-focus-shortcuts")
OPEN = "/usr/bin/open"

lock = threading.Lock()
status = {"msg": None, "msg_ts": 0}
known_shortcuts: set = set()
fast_until = 0.0
token = secrets.token_hex(12)
last_published = {}


def log(*parts):
    print(*parts, file=sys.stderr, flush=True)


def ctl_set(key, value):
    text = value if isinstance(value, str) else json.dumps(value, separators=(",", ":"))
    if last_published.get(key) == text:
        return
    try:
        subprocess.run([OMNIWMCTL, "shell", "set", key, text], capture_output=True, timeout=10)
        last_published[key] = text
    except Exception as exc:  # noqa: BLE001
        log("shell set failed:", exc)


def find_dicts(node, needle):
    """Yield every dict in a JSON tree that has all the keys in `needle`."""
    if isinstance(node, dict):
        if all(k in node for k in needle):
            yield node
        for value in node.values():
            yield from find_dicts(value, needle)
    elif isinstance(node, list):
        for value in node:
            yield from find_dicts(value, needle)


def load_json(name):
    with open(os.path.join(DB, name), "rb") as fh:
        return json.load(fh)


def read_focus():
    """Returns (modes, active_ids, error)."""
    try:
        configs = load_json("ModeConfigurations.json")
        assertions = load_json("Assertions.json")
    except PermissionError:
        return [], set(), "Full Disk Access needed: allow OmniWM in System Settings > Privacy & Security"
    except FileNotFoundError:
        return [], set(), "Focus database not found"
    except Exception as exc:  # noqa: BLE001
        return [], set(), "could not read Focus data: %s" % exc
    modes = []
    seen = set()
    for entry in find_dicts(configs, ("modeIdentifier", "name")):
        ident = entry.get("modeIdentifier")
        # `visibility` is 0 for modes usable on this Mac; a non-zero value (e.g. Mindfulness, which syncs from an
        # iPhone/Watch) means the mode does not exist on this device and its shortcut would fail.
        if entry.get("visibility") not in (0, None):
            continue
        if isinstance(ident, str) and isinstance(entry.get("name"), str) and ident not in seen:
            seen.add(ident)
            symbol = entry.get("symbolImageName")
            modes.append({"id": ident, "name": entry["name"],
                          "symbol": symbol if isinstance(symbol, str) and symbol else None})
    # Only live records: the file also keeps invalidation records (ended sessions) with the same keys.
    # Several live records can coexist (a schedule starting while an older Focus is still recorded), but macOS
    # applies only one: the most recently started, so report just that one as active.
    now = time.time() - 978307200  # Apple reference date (2001-01-01)
    live = []
    for holder in find_dicts(assertions, ("storeAssertionRecords",)):
        records = holder.get("storeAssertionRecords")
        for rec in records if isinstance(records, list) else []:
            started = rec.get("assertionStartDateTimestamp")
            for detail in find_dicts(rec, ("assertionDetailsModeIdentifier",)):
                ident = detail.get("assertionDetailsModeIdentifier")
                ends = detail.get("assertionDetailsUserVisibleEndDate")
                if isinstance(ends, (int, float)) and ends <= now:
                    continue  # scheduled end already passed
                if isinstance(ident, str):
                    live.append((started if isinstance(started, (int, float)) else 0, ident))
    active = {max(live)[1]} if live else set()
    return modes, active, None


def refresh_shortcuts():
    global known_shortcuts
    try:
        out = subprocess.run([SHORTCUTS, "list"], capture_output=True, text=True, timeout=20,
                             stdin=subprocess.DEVNULL).stdout
        known_shortcuts = {line.strip().lower() for line in out.splitlines() if line.strip()}
    except Exception as exc:  # noqa: BLE001
        log("shortcuts list failed:", exc)


def shortcut_for(name):
    return PREFIX + name


def publish(port):
    modes, active, error = read_focus()
    out = []
    for mode in modes:
        entry = {"n": mode["name"], "a": mode["id"] in active,
                 "s": shortcut_for(mode["name"]).lower() in known_shortcuts}
        if mode["symbol"]:
            entry["i"] = mode["symbol"]
        out.append(entry)
    state = {"modes": out, "off": shortcut_for("Off").lower() in known_shortcuts,
             "any": any(e["a"] for e in out)}
    if error:
        state["err"] = error
    with lock:
        if status["msg"] and time.time() - status["msg_ts"] < 20:
            state["msg"] = status["msg"]
    ctl_set("focus_state", state)
    ctl_set("focus_ep", {"port": port, "token": token})


def workflow(actions):
    return {"WFWorkflowActions": actions, "WFWorkflowClientVersion": "2700", "WFWorkflowImportQuestions": [],
            "WFWorkflowInputContentItemClasses": [], "WFWorkflowMinimumClientVersion": 900,
            "WFWorkflowMinimumClientVersionString": "900", "WFWorkflowTypes": [],
            "WFWorkflowIcon": {"WFWorkflowIconStartColor": 431817727, "WFWorkflowIconGlyphNumber": 59511}}


def focus_action(mode, enabled):
    return {"WFWorkflowActionIdentifier": "is.workflow.actions.dnd.set",
            "WFWorkflowActionParameters": {"Enabled": enabled,
                                           "FocusModes": {"Identifier": mode["id"], "DisplayString": mode["name"]}}}


def sign_shortcut(src, out):
    """Signs an unsigned shortcut file; tries the iCloud-contacts mode first, then 'anyone'."""
    for mode in ("people-who-know-me", "anyone"):
        r = subprocess.run([SHORTCUTS, "sign", "-m", mode, "-i", src, "-o", out], capture_output=True, text=True,
                           timeout=60, stdin=subprocess.DEVNULL)
        if r.returncode == 0 and os.path.exists(out):
            return True
        log("shortcuts sign (%s) failed: %s" % (mode, (r.stderr or r.stdout).strip()[:200]))
    return False


def setup_shortcuts():
    """Generates the missing "Focus: <name>" shortcuts and opens them so Shortcuts offers to add each one."""
    modes, _, error = read_focus()
    if error or not modes:
        return False, error or "No Focus modes found"
    refresh_shortcuts()
    wanted = [(m["name"], [focus_action(m, 1)]) for m in modes]
    wanted.append(("Off", [focus_action(m, 0) for m in modes]))
    todo = [(name, actions) for name, actions in wanted if shortcut_for(name).lower() not in known_shortcuts]
    if not todo:
        return True, "All Focus shortcuts already exist"
    os.makedirs(os.path.join(CACHE, "unsigned"), exist_ok=True)
    signed = []
    for name, actions in todo:
        src = os.path.join(CACHE, "unsigned", name.replace("/", "-") + ".shortcut")
        out = os.path.join(CACHE, shortcut_for(name).replace("/", "-") + ".shortcut")
        with open(src, "wb") as fh:
            plistlib.dump(workflow(actions), fh, fmt=plistlib.FMT_BINARY)
        if os.path.exists(out):
            os.remove(out)
        if sign_shortcut(src, out):
            signed.append(out)
    if not signed:
        return False, "Could not sign the shortcuts (is an Apple ID signed in?)"
    subprocess.run([OPEN] + signed, capture_output=True, timeout=30, stdin=subprocess.DEVNULL)
    global fast_until
    fast_until = time.time() + 300
    return True, "Opened %d shortcut(s) in Shortcuts: click Add Shortcut on each" % len(signed)


class Handler(BaseHTTPRequestHandler):
    # HTTP/1.1 so "Expect: 100-continue" (sent by URLSession for POST bodies) is answered; without it the
    # client waits for the 100 while this side waits for the body.
    protocol_version = "HTTP/1.1"

    def log_message(self, *args):  # silence default logging
        pass

    def handle_expect_100(self):
        self.send_response_only(100)
        self.end_headers()
        return True

    def reply(self, code, body):
        data = json.dumps(body).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Connection", "close")
        self.end_headers()
        self.wfile.write(data)

    def do_POST(self):  # noqa: N802
        try:
            self.handle_switch()
        except Exception as exc:  # noqa: BLE001
            import traceback
            log("switch handler failed:", traceback.format_exc().replace("\n", " | "))
            try:
                self.reply(500, {"ok": False, "msg": "helper error: %s" % exc})
            except Exception:  # noqa: BLE001
                pass

    def handle_switch(self):
        self.close_connection = True
        log("switch request", self.path)
        if self.path not in ("/switch", "/setup") or self.headers.get("X-Focus-Token") != token:
            return self.reply(403, {"ok": False})
        if self.path == "/setup":
            ok, message = setup_shortcuts()
            with lock:
                status["msg"], status["msg_ts"] = message, time.time()
            log("setup", "ok" if ok else "failed", message)
            return self.reply(200 if ok else 500, {"ok": ok, "msg": message})
        try:
            length = min(int(self.headers.get("Content-Length", "0")), 2048)
            body = json.loads(self.rfile.read(length) or b"{}")
        except ValueError:
            return self.reply(400, {"ok": False})
        name = body.get("name")
        if not isinstance(name, str) or not name or "\n" in name:
            return self.reply(400, {"ok": False})
        modes, _, _ = read_focus()
        if name != "Off" and name not in {m["name"] for m in modes}:
            return self.reply(404, {"ok": False})
        shortcut = shortcut_for(name)
        refresh_shortcuts()  # always fresh: the user may have deleted or renamed it since the last poll
        if shortcut.lower() not in known_shortcuts:
            # Missing: generate and open it instead of failing.
            ok, message = setup_shortcuts()
            if ok:
                message = "A shortcut was missing. %s, then click again" % message
        else:
            try:
                # stdin must not be our pipe from OmniWM: `shortcuts run` reads it as the shortcut's input and never sees EOF.
                proc = subprocess.run([SHORTCUTS, "run", shortcut], capture_output=True, text=True, timeout=30,
                                      stdin=subprocess.DEVNULL)
                ok = proc.returncode == 0
                message = None if ok else (proc.stderr.strip().splitlines() or ["shortcut failed"])[0][:160]
                if not ok and "does not exist on this device" in proc.stderr:
                    # The shortcut refers to a Focus this Mac does not have (an old "Focus: Off" lists every
                    # synced mode). The helper cannot edit or delete shortcuts, so tell the user how to refresh it.
                    message = ('"%s" is out of date (it uses a Focus that is not on this Mac). '
                               "Delete it in Shortcuts, then click again to regenerate it") % shortcut
            except Exception as exc:  # noqa: BLE001
                ok, message = False, str(exc)[:160]
        with lock:
            status["msg"], status["msg_ts"] = message, time.time()
        log("switch done", name, "ok" if ok else "failed", message or "")
        self.reply(200 if ok else 500, {"ok": ok, "msg": message})


def main():
    server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    port = server.server_address[1]
    threading.Thread(target=server.serve_forever, daemon=True).start()
    refresh_shortcuts()
    next_list = time.time() + LIST_EVERY
    while True:
        publish(port)
        ready, _, _ = select.select([sys.stdin], [], [], POLL)
        if ready and sys.stdin.readline() == "":
            return  # stdin closed: OmniWM is shutting us down
        if time.time() >= next_list or time.time() < fast_until:
            refresh_shortcuts()
            next_list = time.time() + LIST_EVERY


if __name__ == "__main__":
    try:
        main()
    except (KeyboardInterrupt, BrokenPipeError):
        pass
