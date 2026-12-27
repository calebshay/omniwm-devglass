#!/usr/bin/env python3
"""OmniWM provider for the gitbranch widget.

While Ghostty is the frontmost app, asks it (AppleScript) for the working directory of the focused terminal in
the selected tab of its front window, then reads that directory's git state. Publishes it to the widget through
the shell var `git_state` (`omniwmctl shell set`). The first AppleScript call makes macOS ask whether OmniWM may
control Ghostty (System Settings > Privacy & Security > Automation).

Data (short keys): b branch (or short sha), r repo name, p directory (~-shortened), d changed tracked files,
a commits ahead of upstream, n commits behind, live = Ghostty is frontmost, err = a problem to show.
Protocol with OmniWM is JSON Lines on stdin/stdout; we only exit when stdin closes.
"""
import json
import os
import select
import shutil
import subprocess
import sys
import threading
import time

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
OSASCRIPT = "/usr/bin/osascript"
GIT = "/usr/bin/git"
GHOSTTY = "com.mitchellh.ghostty"
SCRIPT = 'tell application "Ghostty" to return working directory of focused terminal of selected tab of front window'
FAST = 0.4   # seconds between checks while Ghostty is frontmost
SLOW = 1.0   # otherwise (so a switch back to Ghostty is noticed quickly)
SLOW_TTL = 4.0  # recompute dirty/ahead/behind (can be slow in big repos) at most this often per directory

last_published = None
git_cache = {}  # cwd -> (time, info)
last_good = None


def log(*parts):
    print(*parts, file=sys.stderr, flush=True)


def run(argv, timeout):
    return subprocess.run(argv, capture_output=True, text=True, timeout=timeout, stdin=subprocess.DEVNULL)


def frontmost_bundle():
    try:
        out = run([OMNIWMCTL, "query", "focused-window"], 5).stdout
        data = json.loads(out)
        return data["result"]["payload"]["window"]["app"]["bundleId"]
    except Exception:  # noqa: BLE001
        return None


def ghostty_cwd():
    """Returns (cwd, error)."""
    try:
        r = run([OSASCRIPT, "-e", SCRIPT], 8)
    except Exception as exc:  # noqa: BLE001
        return None, "could not ask Ghostty: %s" % exc
    if r.returncode != 0:
        text = (r.stderr or "").strip()
        if "-1743" in text or "not allowed" in text.lower():
            return None, "Allow OmniWM to control Ghostty in System Settings > Privacy & Security > Automation"
        if "-1728" in text or "-1719" in text:
            return None, None  # no window / terminal right now
        return None, text.splitlines()[0][:160] if text else "Ghostty did not answer"
    path = r.stdout.strip()
    return (path or None), None


gitdirs = {}      # cwd -> (git dir, repo name) or None
slow = {}         # cwd -> (time, {"d":..,"a":..,"n":..})
slow_busy = set()
slow_lock = threading.Lock()


def locate(cwd):
    """Git dir and repo name for a directory (cached; a process call only the first time)."""
    if cwd in gitdirs:
        return gitdirs[cwd]
    found = None
    try:
        r = run([GIT, "-C", cwd, "rev-parse", "--absolute-git-dir", "--show-toplevel"], 5)
        if r.returncode == 0:
            gitdir, top = r.stdout.splitlines()[:2]
            found = (gitdir, os.path.basename(top))
    except Exception as exc:  # noqa: BLE001
        log("git locate failed:", exc)
    gitdirs[cwd] = found
    return found


def read_head(gitdir):
    """The branch (or short sha) straight from HEAD: no process, so it is instant."""
    try:
        with open(os.path.join(gitdir, "HEAD")) as fh:
            head = fh.read().strip()
    except OSError:
        return None
    return head[len("ref: refs/heads/"):] if head.startswith("ref: refs/heads/") else head[:7]


def compute_slow(cwd):
    info = {}
    try:
        st = run([GIT, "-C", cwd, "--no-optional-locks", "status", "--porcelain=v1", "-uno"], 4)
        info["d"] = len([ln for ln in st.stdout.splitlines() if ln.strip()])
    except subprocess.TimeoutExpired:
        pass  # huge repo: skip the dirty count rather than stall
    try:
        ab = run([GIT, "-C", cwd, "rev-list", "--left-right", "--count", "@{u}...HEAD"], 5)
        if ab.returncode == 0:
            behind, ahead = ab.stdout.split()
            info["a"], info["n"] = int(ahead), int(behind)
    except Exception:  # noqa: BLE001
        pass
    with slow_lock:
        slow[cwd] = (time.time(), info)
        slow_busy.discard(cwd)


def git_info(cwd):
    """Branch now, plus the slower numbers from the background thread when they are fresh enough."""
    loc = locate(cwd)
    if not loc:
        return None
    gitdir, name = loc
    branch = read_head(gitdir)
    if branch is None:
        return None
    info = {"b": branch, "r": name}
    with slow_lock:
        cached = slow.get(cwd)
        stale = cached is None or time.time() - cached[0] > SLOW_TTL
        if stale and cwd not in slow_busy:
            slow_busy.add(cwd)
            threading.Thread(target=compute_slow, args=(cwd,), daemon=True).start()
        if cached:
            info.update(cached[1])
    return info


def short_path(path):
    home = os.path.expanduser("~")
    return "~" + path[len(home):] if path == home or path.startswith(home + "/") else path


def publish(state):
    global last_published
    text = json.dumps(state, separators=(",", ":"), sort_keys=True)
    if text == last_published:
        return
    try:
        run([OMNIWMCTL, "shell", "set", "git_state", text], 10)
        last_published = text
    except Exception as exc:  # noqa: BLE001
        log("shell set failed:", exc)


def tick():
    """One poll; returns the delay until the next one."""
    global last_good
    live = frontmost_bundle() == GHOSTTY
    if live:
        cwd, err = ghostty_cwd()
        if err:
            publish({"err": err, "live": True})
            return SLOW
        if cwd:
            info = git_info(cwd)
            last_good = dict(info or {}, p=short_path(cwd)) if info else {"p": short_path(cwd)}
    if last_good is None:
        publish({"live": live})
    else:
        publish(dict(last_good, live=live))
    return FAST if live else SLOW


def main():
    delay = 0.1
    while True:
        ready, _, _ = select.select([sys.stdin], [], [], delay)
        if ready and sys.stdin.readline() == "":
            return  # stdin closed: OmniWM is shutting us down
        try:
            delay = tick()
        except Exception as exc:  # noqa: BLE001
            log("tick failed:", exc)
            delay = SLOW


if __name__ == "__main__":
    try:
        main()
    except (KeyboardInterrupt, BrokenPipeError):
        pass
