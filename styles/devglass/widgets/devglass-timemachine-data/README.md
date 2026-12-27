# Time Machine data

Data helper (no UI) that publishes Time Machine backup status and offers backup actions. It is consumed by the `devglass-timemachine` widget.

## What it publishes

| Variable | Shape | Meaning | Update |
| --- | --- | --- | --- |
| `timemachine_status` | JSON | `run` backup running, `stopping`, `phase`, `pct` (0..1), `bytes`/`total`, `eta` (seconds), `dest` (destination being backed up to), `last` (epoch of the newest backup), `auto` (automatic backups on), `dests` `[{n, net, last}]` (destination name, network destination, newest backup), `act` (last action failure), `err`, `ts`. | Polled every 3 s while a backup runs, otherwise every 15 s; rewritten only when it changes, and at least once a minute. |
| `timemachine_ep` | `{"port","token"}` | Loopback endpoint (see below). | Once at start. |

## Program

- Runs `tmutil status -X`.
- Reads `/Library/Preferences/com.apple.TimeMachine.plist` (destinations, snapshot dates, AutoBackup), cached for 30 s. Per the provider's comments it is world-readable; it is read-only here.
- Publishes with `omniwmctl shell set`.
- Listens on `127.0.0.1` only, on a random port, with a random per-run token (header `X-TimeMachine-Token`; otherwise 403). POST endpoints (each command times out after 20 s):
  - `/start`: runs `tmutil startbackup` (**starts a backup**).
  - `/stop`: runs `tmutil stopbackup` (**stops the running backup**).
  - `/browse`: runs `open "/System/Applications/Time Machine.app"`.
  - `/settings`: runs `open x-apple.systempreferences:com.apple.Time-Machine-Settings.extension` (System Settings > Time Machine).
- A failed action's message is shown as `act` until the next success.
- Writes no files or caches, makes no outgoing network calls.

## Needs

- `tmutil` (part of macOS) and `omniwmctl`.
