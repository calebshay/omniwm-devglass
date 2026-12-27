#!/usr/bin/env python3
"""OmniWM provider feeding the Devglass island.

* PR alerts moved to the github-data widget (shared GitHub data for bar and island widgets).
* Agent status: follows Herdr's live change stream (`herdr-core events`), with a `herdr-core ls` resync on connect,
  on unknown event types and every RESYNC seconds. Emits an event when an agent goes from working to done, or
  reports any status other than working/done (it probably needs you).
* Island reach: the island POSTs how far it extends past the notch while expanded (/reach); that is folded into the
  island_layout var so the bar pills pull back from the expanded island.
* Click-through: a loopback HTTP endpoint (published as the shell var agent_ep, port + token) lets the island's
  agent rows raise Herdr (switching OmniWM workspace) and focus that agent's terminal (`herdr-app do agent.focus`).

State goes to the island components through shell vars (`omniwmctl shell set`): agent_state and bright_level.
Display geometry (notch edges, frame width per display) is published as display_geometry for the bar pills.
Agent event history persists in ~/Library/Caches/omniwm-island/state.json so a restart does not
re-announce things. Protocol with OmniWM is JSON Lines on stdin/stdout; we only exit when stdin closes.
"""
import ctypes
import atexit
import json
import os
import re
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
HC = find_tool("herdr-core")  # Herdr is optional: without these the agent status / click-through are skipped
HERDR_APP = find_tool("herdr-app")
HERDR_BUNDLE = "dev.herdr.app"
ADDRESS = re.compile(r"^(?:[A-Za-z0-9_-]+/)?t[0-9a-z]+$")
CACHE = os.path.expanduser("~/Library/Caches/omniwm-island")
STATE_FILE = os.path.join(CACHE, "state.json")
RESYNC = 60.0  # safety-net resync; changes normally arrive through the event stream
MAX_EVENTS = 8
TITLE_MAX = 70

lock = threading.Lock()
published = {}
state = {"agent": {"seq": 0, "events": []}}
agents_prev = None  # address -> status, in memory only (a restart re-baselines agents)
agent_where = {}  # address -> label shown for it
events_proc = None
token = secrets.token_hex(12)


def log(*parts):
    print(*parts, file=sys.stderr, flush=True)


def load_state():
    try:
        with open(STATE_FILE) as fh:
            saved = json.load(fh)
        for key in ("agent",):
            if isinstance(saved.get(key), dict):
                state[key].update(saved[key])
    except (OSError, ValueError):
        pass


def save_state():
    try:
        os.makedirs(CACHE, exist_ok=True)
        tmp = STATE_FILE + ".tmp"
        with open(tmp, "w") as fh:
            json.dump(state, fh)
        os.replace(tmp, STATE_FILE)
    except OSError as exc:
        log("could not save state:", exc)


def run(argv, timeout):
    return subprocess.run(argv, capture_output=True, text=True, timeout=timeout, stdin=subprocess.DEVNULL)


def publish(key, value):
    text = json.dumps(value, separators=(",", ":"), ensure_ascii=False)
    while len(text.encode()) > 3900 and value.get("items"):
        value["items"].pop()
        text = json.dumps(value, separators=(",", ":"), ensure_ascii=False)
    if published.get(key) == text:
        return
    try:
        run([OMNIWMCTL, "shell", "set", key, text], 10)
        published[key] = text
    except Exception as exc:  # noqa: BLE001
        log("shell set failed:", exc)


# ---- Agent status ----------------------------------------------------------------------------------------------

def apply_agents(current, labels):
    """current: address -> status for every agent terminal. Diffs against the previous state, emits events, publishes."""
    global agents_prev
    with lock:
        agent_where.clear()
        agent_where.update(labels)
        agent_state = state["agent"]
        if agents_prev is not None:
            for addr, status in current.items():
                before = agents_prev.get(addr)
                if before == "working" and status == "done":
                    kind = "done"
                elif before is not None and before != status and status == "blocked":
                    kind = "wait"
                else:
                    continue
                agent_state["seq"] += 1
                agent_state["events"].insert(0, {"i": agent_state["seq"], "k": kind, "w": labels[addr], "a": addr,
                                                 "ts": int(time.time())})
        agent_state["events"] = agent_state["events"][:MAX_EVENTS]
        agents_prev = current
        working = [a for a, s in current.items() if s == "working"]
        waiting = [a for a, s in current.items() if s == "blocked"]  # idle/unknown agents aren't asking for anything
        shown = (working[:4] + waiting[:4])
        summary = {"seq": agent_state["seq"], "work": len(working), "wait": len(waiting), "total": len(current),
                   "now": [labels[a] for a in shown], "na": shown, "items": list(agent_state["events"])}
    publish("agent_state", summary)


def resync():
    if not HC:
        return
    r = run([HC, "ls"], 6)
    data = json.loads(r.stdout)
    current = {}
    labels = {}
    for t in data.get("terminals", []):
        if t.get("agent") in (None, "zsh", "bash", "fish", "sh"):
            continue
        current[t["address"]] = t.get("status") or "unknown"
        labels[t["address"]] = (t.get("where") or t["address"])[:40]
    apply_agents(current, labels)


def handle_event(line):
    """One line of `herdr-core events --json`: the first is a full snapshot, then JSON-RPC notifications."""
    msg = json.loads(line)
    if "terminals" in msg:
        resync()  # connect (or reconnect): the snapshot has no agent field, so take `ls` as the baseline
        return
    params = msg.get("params") or {}
    kind = params.get("type")
    addr = params.get("terminal")
    if msg.get("method") == "heartbeat" or kind in (None, "turn"):
        return
    with lock:
        known = agents_prev is not None and addr in agents_prev
        current = dict(agents_prev or {})
        labels = dict(agent_where)
    if kind == "status":
        info = (params.get("data") or {}).get("status")
        if not info:  # the agent exited: it no longer reports a status
            if not known:
                return
            current.pop(addr, None)
            labels.pop(addr, None)
        elif not known:
            resync()  # a new agent terminal: need its label and to know it really is an agent
            return
        else:
            current[addr] = info.get("state") or "unknown"
    elif kind == "labels":
        where = ((params.get("data") or {}).get("labels") or {}).get("where")
        if not known or not where or labels.get(addr) == where[:40]:
            return
        labels[addr] = where[:40]
    else:
        resync()  # created, finished, removed...: let `ls` say what changed
        return
    apply_agents(current, labels)


def events_loop():
    global events_proc
    if not HC:
        log("herdr-core not found; agent status disabled")
        return
    delay = 1.0
    while True:
        try:
            events_proc = subprocess.Popen([HC, "events", "--json"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                                           stdin=subprocess.DEVNULL, text=True)
            for line in events_proc.stdout:
                delay = 1.0
                try:
                    handle_event(line)
                except Exception as exc:  # noqa: BLE001
                    log("event failed:", exc)
            events_proc.wait()
        except Exception as exc:  # noqa: BLE001
            log("event stream failed:", exc)
        log("event stream ended; retrying in", delay)
        time.sleep(delay)
        delay = min(30.0, delay * 2)


def stop_events():
    if events_proc and events_proc.poll() is None:
        events_proc.terminate()


# ---- Click-through ---------------------------------------------------------------------------------------------
# Raise Herdr (OmniWM switches to its workspace) and ask it to focus the agent's terminal.

def focus_agent(addr):
    if not HERDR_APP:
        return False, "herdr-app not found"
    listing = run([OMNIWMCTL, "query", "windows", "--bundle-id", HERDR_BUNDLE, "--format", "json"], 8)
    windows = json.loads(listing.stdout)["result"]["payload"]["windows"]
    if windows:
        run([OMNIWMCTL, "window", "navigate", windows[0]["id"]], 8)
    done = run([HERDR_APP, "do", "agent.focus", "--terminal", addr], 8)
    return done.returncode == 0, (done.stderr.strip().splitlines() or [""])[0][:160]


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
        global reach
        self.close_connection = True
        if self.path not in ("/focus", "/reach") or self.headers.get("X-Island-Token") != token:
            return self.reply(403, {"ok": False})
        if self.path == "/reach":
            try:
                length = min(int(self.headers.get("Content-Length", "0")), 128)
                value = float(json.loads(self.rfile.read(length) or b"{}")["reach"])
            except (ValueError, KeyError, TypeError):
                return self.reply(400, {"ok": False})
            reach = min(max(value, 0.0), 600.0)
            publish_layout()
            return self.reply(200, {"ok": True})
        try:
            length = min(int(self.headers.get("Content-Length", "0")), 512)
            body = json.loads(self.rfile.read(length) or b"{}")
        except ValueError:
            return self.reply(400, {"ok": False})
        addr = body.get("a")
        if addr is None and isinstance(body.get("w"), str):
            # Events saved before addresses were recorded only have the label: use the agent that carries it now.
            with lock:
                addr = next((a for a, w in agent_where.items() if w == body["w"]), None)
            if addr is None:
                return self.reply(404, {"ok": False, "msg": "no live agent for that label"})
        if not isinstance(addr, str) or not ADDRESS.match(addr):
            return self.reply(400, {"ok": False})
        try:
            ok, message = focus_agent(addr)
        except Exception as exc:  # noqa: BLE001
            ok, message = False, str(exc)[:160]
        log("focus", addr, "ok" if ok else "failed", message)
        self.reply(200 if ok else 500, {"ok": ok, "msg": message})


def start_server():
    server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    publish_text("agent_ep", json.dumps({"port": server.server_address[1], "token": token}, separators=(",", ":")))


# ---- Display brightness ----------------------------------------------------------------------------------------
# OmniWM's own brightness value only refreshes at certain moments (not after the hardware keys), so the island
# HUD reads it here: DisplayServicesGetBrightness is a read-only call (macOS private framework, the one System
# Settings uses). Published as the shell var bright_level (whole percent) whenever it changes.

def brightness_loop():
    try:
        ds = ctypes.CDLL("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices")
        cg = ctypes.CDLL("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics")
        cg.CGMainDisplayID.restype = ctypes.c_uint32
        ds.DisplayServicesGetBrightness.argtypes = [ctypes.c_uint32, ctypes.POINTER(ctypes.c_float)]
        ds.DisplayServicesGetBrightness.restype = ctypes.c_int
    except (OSError, AttributeError) as exc:
        log("brightness unavailable:", exc)
        return
    last = None
    while True:
        value = ctypes.c_float(-1)
        try:
            if ds.DisplayServicesGetBrightness(cg.CGMainDisplayID(), ctypes.byref(value)) == 0 and value.value >= 0:
                percent = int(round(value.value * 100))
                if percent != last:
                    last = percent
                    publish("bright_level", {"v": percent, "t": time.time(), "items": []})
        except Exception as exc:  # noqa: BLE001
            log("brightness read failed:", exc)
        time.sleep(0.25)


# ---- Island layout ---------------------------------------------------------------------------------------------
# The bar pills (lpill, rpill, islandgap) size themselves around the compact island but cannot read another widget's
# settings, so the two island settings that decide that spacing are republished here as the shell var island_layout
# ("<wing points>,<pillTighten>"). OmniWM rewrites shell.luau whenever the settings panel changes them; the defaults
# match widgets/devisland/settings.luau and are used when a key is absent.

SHELL_LUAU = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "shell.luau"))
WING = 70.0  # keep in sync with lib/lake/layout.luau
LAYOUT_DEFAULTS = {"compactWings": True, "pillTighten": 0.0}
LAYOUT_POLL = 0.1


def read_layout():
    try:
        with open(SHELL_LUAU, encoding="utf-8") as fh:
            text = fh.read()
    except OSError as exc:
        log("cannot read shell.luau:", exc)
        return None
    values = dict(LAYOUT_DEFAULTS)
    # Comments are stripped first so a commented-out example never wins; the last assignment in the file is used.
    code = re.sub(r"--[^\n]*", "", text)
    wings = re.findall(r"^\s*compactWings\s*=\s*(true|false)\b", code, re.M)
    if wings:
        values["compactWings"] = wings[-1] == "true"
    tighten = re.findall(r"^\s*pillTighten\s*=\s*(-?\d+(?:\.\d+)?)", code, re.M)
    if tighten:
        values["pillTighten"] = float(tighten[-1])
    return values


layout_base = (WING, 0.0)  # (wing points, pill tightening) from the island settings
reach = 0.0  # points the expanded island reaches past each side of the notch (0 when it is not expanded)


def publish_layout():
    """island_layout is the settings' wing, or the expanded island's reach when that is wider, so the bar pills follow
    the island when it expands and back."""
    wing, tighten = layout_base
    publish_text("island_layout", "%g,%g" % (max(wing, reach), tighten))


def layout_loop():
    global layout_base
    stamp = None
    while True:
        try:
            mtime = os.stat(SHELL_LUAU).st_mtime_ns
            if mtime != stamp:
                values = read_layout()
                if values is not None:
                    stamp = mtime
                    layout_base = (WING if values["compactWings"] else 0, values["pillTighten"])
                    publish_layout()
        except OSError as exc:
            log("layout watch failed:", exc)
        time.sleep(LAYOUT_POLL)


# ---- Display geometry ------------------------------------------------------------------------------------------
# Bar widgets cannot see the island (ctx.data.island is nil for them) and ctx.data.system.displays has no names or notch,
# so the real per-display geometry from `omniwmctl query displays` is published as the shell var display_geometry:
# JSON keyed by display id, uuid and name, each {"w": frame width (points), "ns": notch start, "ne": notch end} (ns/ne
# only on notched displays, in points from the display's left edge). lib/lake/display.luau reads it.
DISPLAY_POLL = 2.0


def read_displays():
    proc = run([OMNIWMCTL, "query", "displays", "--format", "json"], 10)
    displays = json.loads(proc.stdout)["result"]["payload"]["displays"]
    out = {}
    for d in displays:
        frame = d.get("frame") or {}
        width, left = frame.get("width"), frame.get("x") or 0
        if not isinstance(width, (int, float)) or width <= 0:
            continue
        entry = {"w": round(width, 2)}
        notch = d.get("notch")
        if d.get("hasNotch") and isinstance(notch, dict):
            start, end = notch.get("start"), notch.get("end")
            if isinstance(start, (int, float)) and isinstance(end, (int, float)):
                # The notch is centred on the panel: if the reported span is closer to the global centre, it is in
                # global coordinates, so make it display-local.
                mid = (start + end) / 2
                if abs(mid - (left + width / 2)) < abs(mid - width / 2):
                    start, end = start - left, end - left
                if 0 < start < end < width:
                    entry["ns"], entry["ne"] = round(start, 2), round(end, 2)
        for key in (d.get("id"), d.get("uuid"), d.get("name")):
            if isinstance(key, str) and key and key not in out:
                out[key] = entry
    return out


def display_loop():
    while True:
        try:
            geometry = read_displays()
            if geometry:
                publish_text("display_geometry", json.dumps(geometry, separators=(",", ":"), ensure_ascii=False, sort_keys=True))
        except Exception as exc:  # noqa: BLE001
            log("display geometry failed:", exc)
        time.sleep(DISPLAY_POLL)


def publish_text(key, text):
    if published.get(key) == text:
        return
    try:
        run([OMNIWMCTL, "shell", "set", key, text], 10)
        published[key] = text
    except Exception as exc:  # noqa: BLE001
        log("shell set failed:", exc)


def guarded(fn, name):
    try:
        fn()
    except Exception as exc:  # noqa: BLE001
        log(name, "failed:", exc)


def main():
    load_state()
    threading.Thread(target=brightness_loop, daemon=True).start()
    threading.Thread(target=layout_loop, daemon=True).start()
    threading.Thread(target=display_loop, daemon=True).start()
    atexit.register(stop_events)
    guarded(start_server, "click endpoint")
    threading.Thread(target=events_loop, daemon=True).start()
    while True:
        ready, _, _ = select.select([sys.stdin], [], [], RESYNC)
        if ready and sys.stdin.readline() == "":
            save_state()
            return  # stdin closed: OmniWM is shutting us down
        if not ready:
            guarded(resync, "agent resync")


if __name__ == "__main__":
    try:
        main()
    except (KeyboardInterrupt, BrokenPipeError):
        pass
