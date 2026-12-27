# Git branch

Data helper (no UI) that publishes the git state of the working directory of Ghostty's focused terminal. It is consumed by the `gitbranch` widget.

## What it publishes

| Variable | Shape | Meaning | Update |
| --- | --- | --- | --- |
| `git_state` | JSON with short keys | `b` branch (or 7-character sha when detached), `r` repo name, `p` directory (home shortened to `~`), `d` changed tracked files, `a` commits ahead of upstream, `n` commits behind, `live` true while Ghostty is the frontmost app, `err` a problem to show. | Checked every 0.4 s while Ghostty is frontmost, otherwise every 1 s; rewritten only when it changes. When Ghostty is not frontmost, the last good state is republished with `live` false. |

## Program

Each check:

- Runs `omniwmctl query focused-window` to see whether the frontmost app is Ghostty (`com.mitchellh.ghostty`).
- If so, runs `/usr/bin/osascript` with `tell application "Ghostty" to return working directory of focused terminal of selected tab of front window`. This is read-only.
- For that directory, runs `/usr/bin/git -C <dir> rev-parse --absolute-git-dir --show-toplevel` (cached per directory) and reads `<git dir>/HEAD` directly for the branch.
- In a background thread, at most every 4 s per directory, runs `git status --porcelain=v1 -uno` (with `--no-optional-locks`, 4 s timeout) and `git rev-list --left-right --count @{u}...HEAD` (5 s timeout).
- Publishes with `omniwmctl shell set git_state <json>`.

It does not modify any repository and writes no files or caches. It opens no network connections and listens on no port.

## Needs

- Ghostty.
- macOS Automation permission for OmniWM to control Ghostty (System Settings > Privacy & Security > Automation); the first AppleScript call triggers the prompt. Without it `err` tells you so.
- `omniwmctl`.
