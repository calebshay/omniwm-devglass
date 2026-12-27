#!/usr/bin/env python3
"""OmniWM provider: Tailscale status from the tailscale CLI (works with the open-source daemon, no GUI app needed).

Runs `tailscale status --json` every few seconds (it only talks to the local daemon) and publishes one shell var,
`tailscale_status`, that any widget reads from `ctx.data.vars`:

  tailscale_ep       {"port", "token"}  loopback endpoint for actions (POST, header X-Tailscale-Token):
                       /connect {"on": true|false}      tailscale up / down
                       /exit    {"node": name or ""}    tailscale set --exit-node (empty clears it); only exit-node peers
                     An action's failure message appears as "act" in tailscale_status until the next success.

  {"ts": epoch, "state": BackendState ("Running", "Stopped", "NeedsLogin", ...) or "missing"/"error",
   "err": message (only on missing/error), "self": {"n": name, "ip": tailscale IPv4}, "net": tailnet name,
   "exit": name of the active exit node or absent, "health": [warnings],
   "peers": [{"n": name, "ip": IPv4, "os": OS, "on": online (only when true), "x": active exit node (only when true),
              "xo": can be an exit node (only when true)}]}

Peers are sorted online first, then by name, and trimmed to fit the 4096-byte shell var limit.
Protocol with OmniWM is JSON Lines on stdin/stdout; we only exit when stdin closes.
"""
import json
import os
import select
import secrets
import shutil
import subprocess
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

INTERVAL = 10.0
VAR_MAX = 4000  # bytes; OmniWM rejects shell var values over 4096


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
TAILSCALE = find_tool("tailscale", ("/Applications/Tailscale.app/Contents/MacOS",))
published = None
published_at = 0.0
lock = threading.Lock()
token = secrets.token_hex(12)
last_action_error = None
last = {}


def log(*parts):
    print(*parts, file=sys.stderr, flush=True)


def run(argv, timeout):
    return subprocess.run(argv, capture_output=True, text=True, timeout=timeout, stdin=subprocess.DEVNULL)


def ipv4(addresses):
    for address in addresses or []:
        if "." in address:
            return address
    return (addresses or [""])[0]


def snapshot():
    if not TAILSCALE:
        return {"state": "missing", "err": "tailscale CLI not found"}
    try:
        r = run([TAILSCALE, "status", "--json"], 8)
    except Exception as exc:  # noqa: BLE001
        return {"state": "error", "err": str(exc)[:120]}
    try:
        data = json.loads(r.stdout)
    except ValueError:
        return {"state": "error", "err": ((r.stderr or r.stdout).strip() or "no answer from tailscaled")[:120]}
    me = data.get("Self") or {}
    out = {"state": data.get("BackendState", "error"), "self": {"n": me.get("HostName", ""), "ip": ipv4(data.get("TailscaleIPs") or me.get("TailscaleIPs"))},
           "net": (data.get("CurrentTailnet") or {}).get("Name", ""), "health": []}
    if out["state"] == "Running":  # while stopped or logged out, health only repeats the state or holds stale relay errors
        out["health"] = [str(h)[:200] for h in (data.get("Health") or []) if "is stopped" not in str(h)][:3]
    peers = []
    for peer in (data.get("Peer") or {}).values():
        item = {"n": peer.get("HostName", ""), "ip": ipv4(peer.get("TailscaleIPs")), "os": peer.get("OS", "")}
        if peer.get("Online"):
            item["on"] = True
        if peer.get("ExitNode"):
            item["x"] = True
            out["exit"] = item["n"]
        if peer.get("ExitNodeOption"):
            item["xo"] = True
        peers.append(item)
    peers.sort(key=lambda p: (not p.get("on"), p["n"].lower()))
    out["peers"] = peers
    if last_action_error:
        out["act"] = last_action_error
    return out


def publish(value):
    global published, published_at
    last.clear()
    last.update(value)
    value["ts"] = int(time.time())
    while True:
        text = json.dumps(value, separators=(",", ":"), ensure_ascii=False)
        if len(text.encode()) <= VAR_MAX or not value.get("peers"):
            break
        value["peers"].pop()
    # Compare without the timestamp so an unchanged tailnet does not rewrite the var every poll.
    stable = json.dumps({k: v for k, v in value.items() if k != "ts"}, sort_keys=True)
    # Unchanged status is not rewritten, except once a minute so the var heals if something else overwrote it.
    if stable == published and time.time() - published_at < 60:
        return
    try:
        r = run([OMNIWMCTL, "shell", "set", "tailscale_status", text], 10)
        if r.returncode != 0:
            log("shell set failed:", (r.stderr or r.stdout).strip()[:120])
            return
        published = stable
        published_at = time.time()
    except Exception as exc:  # noqa: BLE001
        log("shell set failed:", exc)


def act(argv, timeout):
    """Run a tailscale command; remember its failure for the popout, republish right away."""
    global last_action_error
    try:
        r = run([TAILSCALE] + argv, timeout)
        failed = r.returncode != 0
        message = ((r.stderr or r.stdout).strip().splitlines() or ["failed"])[-1][:120]
    except subprocess.TimeoutExpired:
        failed, message = True, "timed out (needs login? run tailscale up in a terminal)"
    except Exception as exc:  # noqa: BLE001
        failed, message = True, str(exc)[:120]
    with lock:
        last_action_error = message if failed else None
        publish(snapshot())
    return not failed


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
        if self.path not in ("/connect", "/exit") or self.headers.get("X-Tailscale-Token") != token or not TAILSCALE:
            return self.reply(403, {"ok": False})
        try:
            length = min(int(self.headers.get("Content-Length", "0")), 512)
            body = json.loads(self.rfile.read(length) or b"{}")
        except ValueError:
            return self.reply(400, {"ok": False})
        if self.path == "/connect":
            if not isinstance(body.get("on"), bool):
                return self.reply(400, {"ok": False})
            ok = act(["up"] if body["on"] else ["down"], 20)
        else:
            node = body.get("node")
            if not isinstance(node, str):
                return self.reply(400, {"ok": False})
            ip = ""
            if node:
                ip = next((p["ip"] for p in last.get("peers", []) if p["n"] == node and p.get("xo")), "")
                if not ip:
                    return self.reply(404, {"ok": False, "msg": "not an exit node"})
            ok = act(["set", "--exit-node=" + ip], 20)
        self.reply(200 if ok else 500, {"ok": ok})


def start_endpoint():
    server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    text = json.dumps({"port": server.server_address[1], "token": token}, separators=(",", ":"))
    try:
        run([OMNIWMCTL, "shell", "set", "tailscale_ep", text], 10)
    except Exception as exc:  # noqa: BLE001
        log("shell set failed:", exc)


def main():
    start_endpoint()
    next_poll = 0.0
    while True:
        if time.time() >= next_poll:
            with lock:
                publish(snapshot())
            next_poll = time.time() + INTERVAL
        ready, _, _ = select.select([sys.stdin], [], [], 2.0)
        if ready and sys.stdin.readline() == "":
            return  # stdin closed: OmniWM is shutting us down


if __name__ == "__main__":
    try:
        main()
    except (KeyboardInterrupt, BrokenPipeError):
        pass
