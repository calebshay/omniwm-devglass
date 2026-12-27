# Energy data

Data helper (no UI) that publishes the apps currently using significant energy, as macOS lists in its battery menu. It is read by the battery popout through the shared battery library (`lib/battery.luau`).

## What it publishes

| Variable | Shape | Meaning | Update |
| --- | --- | --- | --- |
| `energy_apps` | JSON `[{"n": "App Name", "p": 42.5}, ...]` | Heaviest apps first: `n` is the app bundle name, `p` the summed Energy Impact (one decimal). Only apps with impact >= 12, at most 5. `[]` when none. | A sample every 30 s (a sample itself takes about 2 s); the variable is only rewritten when the list changes. |

## Program

`provider.py` runs for as long as OmniWM keeps it alive and exits when its stdin closes.

- Runs `/usr/bin/ps -axo pid=,comm=` to map each process to the outermost `.app` bundle in its path, so helper processes count toward their app.
- Runs `/usr/bin/top -l 2 -s 2 -n 40 -o power -stats pid,power` and uses the second listing (the first has no delta).
- Publishes the result with `omniwmctl shell set energy_apps <json>`.
- Reads no files, writes no files or caches, opens no network connections and listens on no port. It does not change system state.

## Needs

- `omniwmctl` (found on `PATH`, in `/opt/homebrew/bin`, `/usr/local/bin`, `~/.local/bin`, or inside `OmniWM.app/Contents/MacOS`).
