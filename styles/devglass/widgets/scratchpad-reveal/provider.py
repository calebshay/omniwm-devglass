#!/usr/bin/env python3
"""OmniWM provider: opens the scratchpad slot of a freshly joined window.

A window rule (`omniwmctl rule add --bundle-id com.google.Chrome --title-regex '^Meet - ' --scratchpad 3`) puts Chrome's
Meet picture-in-picture window in scratchpad slot 3, but a rule-joined window starts parked. This provider polls the
window list (4x a second), and the first time it sees a matching window that is in a scratchpad slot and hidden, it reveals that slot
(`omniwmctl command scratchpad toggle N`). Each window is revealed once, so parking it again by hand sticks. Windows
that already exist when the provider starts are left alone. A revealed slot follows you across workspaces.

It only reads the window list and toggles a slot, and publishes nothing. Protocol with OmniWM: we exit when stdin closes.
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
BUNDLE_ID = "com.google.Chrome"
TITLE = re.compile(r"^Meet - ")
POLL = 0.25


def log(*parts):
    print(*parts, file=sys.stderr, flush=True)


def windows():
    out = subprocess.run([OMNIWMCTL, "query", "windows", "--bundle-id", BUNDLE_ID, "--format", "json"],
                         capture_output=True, text=True, timeout=8, stdin=subprocess.DEVNULL)
    return json.loads(out.stdout)["result"]["payload"]["windows"]


def focused_id():
    out = subprocess.run([OMNIWMCTL, "query", "windows", "--focused", "--format", "json"],
                         capture_output=True, text=True, timeout=8, stdin=subprocess.DEVNULL)
    listing = json.loads(out.stdout)["result"]["payload"]["windows"]
    return listing[0]["id"] if listing else None


def matching(listing):
    return {w["id"]: w for w in listing if w.get("isScratchpad") and TITLE.match(w.get("title") or "")}


def main():
    seen = None  # window ids already handled; None until the first sweep (existing windows are only recorded)
    present = set()  # matching windows from the previous sweep
    last_focus = None  # last focused window that was not a Meet PiP, tracked while one exists
    while True:
        try:
            found = matching(windows())
            if found:
                current = focused_id()
                if current and current not in found:
                    last_focus = current
            # A PiP just closed: OmniWM falls back to the last Chrome window (often on another workspace); go back.
            if present - set(found) and last_focus and seen is not None:
                subprocess.run([OMNIWMCTL, "window", "focus", last_focus],
                               capture_output=True, timeout=8, stdin=subprocess.DEVNULL)
                log("refocused", last_focus, "after PiP closed")
            present = set(found)
            if seen is None:
                seen = set(found)
            else:
                for wid, w in found.items():
                    if wid in seen:
                        continue
                    seen.add(wid)
                    slot = w.get("scratchpadIndex")
                    # Hidden and parked by its slot: reveal. (Toggling a visible slot would hide it.)
                    if slot and not w.get("isVisible") and w.get("hiddenReason") == "scratchpad":
                        before = focused_id()
                        subprocess.run([OMNIWMCTL, "command", "scratchpad", "toggle", str(slot)],
                                       capture_output=True, timeout=8, stdin=subprocess.DEVNULL)
                        # Revealing a slot focuses it; hand focus back to what you were using.
                        if before and before != wid:
                            subprocess.run([OMNIWMCTL, "window", "focus", before],
                                           capture_output=True, timeout=8, stdin=subprocess.DEVNULL)
                        log("revealed scratchpad", slot, "for", w.get("title"))
                seen &= set(found)
        except Exception as exc:  # noqa: BLE001
            log("poll failed:", exc)
        ready, _, _ = select.select([sys.stdin], [], [], POLL)
        if ready and sys.stdin.readline() == "":
            return


if __name__ == "__main__":
    main()
