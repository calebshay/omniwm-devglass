# Tailscale data

Data helper (no UI) that publishes the Tailscale status and lets a widget connect, disconnect and choose an exit node. It is consumed by the `devglass-tailscale` widget.

## What it publishes

| Variable | Shape | Meaning | Update |
| --- | --- | --- | --- |
| `tailscale_status` | JSON | `state` (BackendState such as `Running`, `Stopped`, `NeedsLogin`, or `missing`/`error`), `err`, `self` `{n, ip}`, `net` (tailnet name), `exit` (active exit node), `health` (up to 3 warnings), `peers` `[{n, ip, os, on?, x?, xo?}]` (online first, then by name; `x` active exit node, `xo` can be an exit node), `act` (last action failure), `ts`. Peers are trimmed to fit the 4096-byte limit. | Every 10 s; rewritten only when it changes, and at least once a minute. |
| `tailscale_ep` | `{"port","token"}` | Loopback endpoint (see below). | Once at start. |

## Program

- Runs `tailscale status --json` every 10 s. This only talks to the local daemon.
- Publishes with `omniwmctl shell set`.
- Listens on `127.0.0.1` only, on a random port, with a random per-run token (header `X-Tailscale-Token`; otherwise 403). POST endpoints (body limited to 512 bytes, each command times out after 20 s):
  - `/connect` with `{"on": true|false}`: runs `tailscale up` or `tailscale down`. **This connects or disconnects the VPN.**
  - `/exit` with `{"node": "<name>"}`: runs `tailscale set --exit-node=<that peer's IPv4>`; an empty name clears the exit node. Only peers currently marked as able to be exit nodes are accepted (404 otherwise). **This changes how traffic is routed.**
- A failed action's message is shown as `act` until the next success.
- Reads and writes no files, and makes no outgoing network calls of its own.

## Needs

- The `tailscale` CLI, found on `PATH`, in `/opt/homebrew/bin`, `/usr/local/bin`, `~/.local/bin`, or `/Applications/Tailscale.app/Contents/MacOS`. Without it, `state` is `missing`.
- A running local Tailscale daemon.
- `omniwmctl`.

## Notes

- If `tailscale up` needs a login, the action times out; run it once in a terminal.
