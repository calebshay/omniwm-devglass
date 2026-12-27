# Island data

Data helper (no UI) feeding the Devglass island and bar pills with agent status, display brightness, and layout and display geometry. Consumers: the `agents` widget (`agent_state`, `agent_ep`), `devisland` (`agent_ep`, `island_layout`), `vol-hud` (`bright_level`), and the shared layout/display libraries (`lib/lake/layout.luau`, `lib/lake/display.luau`) used by the island and the bar pills.

## What it publishes

| Variable | Shape | Meaning | Update |
| --- | --- | --- | --- |
| `agent_state` | `{"seq","work","wait","total","now","na","items"}` | Counts of Herdr agent terminals that are working / blocked (waiting for you), labels and addresses of up to 4 + 4 of them, and up to 8 recent events (`done`: working to done; `wait`: changed to blocked). | On Herdr events; full resync every 60 s. |
| `agent_ep` | `{"port","token"}` | Loopback endpoint (see below). | Once at start. |
| `bright_level` | `{"v": percent, "t": time, "items": []}` | Main display brightness, whole percent. | Read 4 times a second; published on change. |
| `island_layout` | `"<wing points>,<pillTighten>"` | From `compactWings` and `pillTighten` in `shell.luau` (defaults 70 and 0), with the wing widened to the island's reported reach while expanded. | `shell.luau` is checked every 0.1 s; also on each `/reach` request. |
| `display_geometry` | JSON keyed by display id, uuid and name: `{"w", "ns"?, "ne"?}` | Frame width and notch start/end in points. | Every 2 s; published on change. |

## Program

- Runs `herdr-core ls` (on connect, on unknown events and every 60 s) and keeps `herdr-core events --json` running, restarting it with back-off if it ends. Without `herdr-core`, agent status is disabled.
- Runs `omniwmctl query displays --format json` every 2 s.
- Reads brightness read-only through the private `DisplayServices` framework (`DisplayServicesGetBrightness`) via `ctypes`.
- Reads `shell.luau` (three folders above this widget's folder) and parses the two settings with regular expressions. It never writes it.
- Publishes with `omniwmctl shell set`.
- Listens on `127.0.0.1` only, on a random port, with a random per-run token (header `X-Island-Token`; otherwise 403). POST endpoints:
  - `/reach` with `{"reach": n}`: the island reports how far it extends past the notch; clamped to 0-600.
  - `/focus` with the agent's terminal address `{"a": "..."}` (or its label `{"w": "..."}`, resolved to a live agent's address): runs `omniwmctl query windows --bundle-id dev.herdr.app`, `omniwmctl window navigate <window id>` to raise Herdr (which switches OmniWM workspace), then `herdr-app do agent.focus --terminal <address>`. Addresses must match a strict pattern.
- Writes `~/Library/Caches/omniwm-island/state.json` (agent event history, so a restart does not re-announce).
- No outgoing network calls.

## Needs

- `omniwmctl`.
- Herdr (`herdr-core`, `herdr-app`) for agent status and click-through; optional.
