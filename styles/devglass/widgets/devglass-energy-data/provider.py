#!/usr/bin/env python3
"""OmniWM provider: which apps are using significant energy (the list macOS shows in its battery menu).

Samples `top -o power` (Energy Impact) every INTERVAL seconds, folds helper processes into their app bundle through the
process path, and publishes the heaviest apps as the shell var `energy_apps`:
    [{"n": "Google Chrome", "p": 42.5}, ...]   (JSON, heaviest first, only apps above MIN_IMPACT)
Widgets read it from ctx.data.vars.energy_apps. Protocol with OmniWM: we exit when stdin closes.
"""
import json
import os
import re
import select
import shutil
import subprocess
import sys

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
INTERVAL = 30.0   # seconds between samples (a sample itself takes ~2s)
MIN_IMPACT = 12.0  # Energy Impact below this is not "significant"
MAX_APPS = 5
APP = re.compile(r"/([^/]+)\.app(?:/|$)")


def log(*parts):
    print(*parts, file=sys.stderr, flush=True)


def run(argv, timeout):
    return subprocess.run(argv, capture_output=True, text=True, timeout=timeout, stdin=subprocess.DEVNULL)


def app_names():
    """pid -> outermost .app bundle name, for every running process that lives in one."""
    names = {}
    for line in run(["/bin/ps", "-axo", "pid=,comm="], 10).stdout.splitlines():
        pid, _, path = line.strip().partition(" ")
        match = APP.search(path)
        if pid.isdigit() and match:
            names[int(pid)] = match.group(1)
    return names


def sample():
    # Two samples: the first has no delta. Keep only the second listing.
    out = run(["/usr/bin/top", "-l", "2", "-s", "2", "-n", "40", "-o", "power", "-stats", "pid,power"], 30).stdout
    block = out.split("PID")[-1]
    rows = {}
    for line in block.splitlines()[1:]:
        parts = line.split()
        if len(parts) == 2 and parts[0].isdigit():
            try:
                rows[int(parts[0])] = float(parts[1])
            except ValueError:
                pass
    return rows


def apps():
    names = app_names()
    totals = {}
    for pid, power in sample().items():
        name = names.get(pid)
        if name:
            totals[name] = totals.get(name, 0.0) + power
    ranked = sorted(((p, n) for n, p in totals.items() if p >= MIN_IMPACT), reverse=True)[:MAX_APPS]
    return [{"n": n, "p": round(p, 1)} for p, n in ranked]


def main():
    last = None
    while True:
        try:
            text = json.dumps(apps(), separators=(",", ":"), ensure_ascii=False)
            if text != last:
                r = run([OMNIWMCTL, "shell", "set", "energy_apps", text], 10)
                if r.returncode == 0:
                    last = text
                else:
                    log("shell set failed:", (r.stderr or r.stdout).strip()[:120])
        except Exception as exc:  # noqa: BLE001
            log("sample failed:", exc)
        ready, _, _ = select.select([sys.stdin], [], [], INTERVAL)
        if ready and sys.stdin.readline() == "":
            return


if __name__ == "__main__":
    main()
