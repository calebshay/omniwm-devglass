#!/usr/bin/env python3
"""OmniWM provider for the Timer component: plays a macOS system sound when a timer ends.

Protocol (JSON Lines, see OmniWM's provider docs): we read frames from stdin and answer on stdout.
    ["action", "<id>", "play", {"sound": "Glass", "count": 2}]   -> plays /System/Library/Sounds/Glass.aiff `count` times
    ["action", "<id>", "stop", {}]                               -> stops a sound that is still playing
    ["result", "<id>", true, <value>] / ["result", "<id>", false, "<error>"]  is our reply.
Only fixed system sounds are ever played, by name from SOUNDS, through /usr/bin/afplay. No network, no files written.
We exit when stdin closes.
"""
import json
import subprocess
import sys
import threading
import time

SOUND_DIR = "/System/Library/Sounds"
SOUNDS = {"Basso", "Blow", "Bottle", "Frog", "Funk", "Glass", "Hero", "Morse", "Ping", "Pop", "Purr", "Sosumi", "Submarine", "Tink"}
MAX_COUNT = 5
GAP = 0.35  # seconds between repeats

lock = threading.Lock()
generation = 0       # bumping it cancels any playback in progress
current = None       # the running afplay process


def reply(request_id, ok, value=None):
    sys.stdout.write(json.dumps(["result", request_id, ok, value], separators=(",", ":")) + "\n")
    sys.stdout.flush()


def stop():
    global generation, current
    with lock:
        generation += 1
        process = current
    if process is not None and process.poll() is None:
        process.terminate()


def play(sound, count):
    global generation, current
    with lock:
        generation += 1
        mine = generation
        previous = current
    if previous is not None and previous.poll() is None:
        previous.terminate()
    path = "%s/%s.aiff" % (SOUND_DIR, sound)
    for _ in range(count):
        with lock:
            if generation != mine:
                return
            try:
                current = subprocess.Popen(["/usr/bin/afplay", path], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            except OSError as exc:
                sys.stderr.write("afplay failed: %s\n" % exc)
                return
            process = current
        try:
            process.wait(timeout=30)
        except subprocess.TimeoutExpired:
            process.kill()
        time.sleep(GAP)


def handle(frame):
    if not isinstance(frame, list) or len(frame) < 3 or frame[0] != "action":
        return
    request_id, name = frame[1], frame[2]
    args = frame[3] if len(frame) > 3 and isinstance(frame[3], dict) else {}
    if name == "play":
        sound = args.get("sound")
        if sound not in SOUNDS:
            reply(request_id, False, "unknown sound")
            return
        try:
            count = max(1, min(MAX_COUNT, int(args.get("count", 1))))
        except (TypeError, ValueError):
            count = 1
        threading.Thread(target=play, args=(sound, count), daemon=True).start()
        reply(request_id, True, None)
    elif name == "stop":
        stop()
        reply(request_id, True, None)
    else:
        reply(request_id, False, "unknown action")


def main():
    for line in sys.stdin:
        try:
            handle(json.loads(line))
        except (ValueError, TypeError) as exc:
            sys.stderr.write("bad frame: %s\n" % exc)
    stop()


if __name__ == "__main__":
    main()
