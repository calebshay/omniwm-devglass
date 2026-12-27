# Focus

Data helper (no UI) that publishes the macOS Focus modes and the active one, and switches Focus on request. It is consumed by the `devglass-focus` widget.

## What it publishes

| Variable | Shape | Meaning | Update |
| --- | --- | --- | --- |
| `focus_state` | JSON `{"modes": [{"n", "a", "s", "i"?}], "off", "any", "err"?, "msg"?}` | `n` mode name, `a` active, `s` a `Focus: <name>` shortcut exists, `i` SF Symbol name (when set). `off` is true if a `Focus: Off` shortcut exists, `any` if some mode is active, `err` a problem to show, `msg` the last action message (shown for 20 s). | Checked every 3 s; rewritten only when it changes. |
| `focus_ep` | JSON `{"port", "token"}` | Loopback endpoint of this helper (see below). | Checked every 3 s; rewritten only when it changes. |

## Program

- **Reads** `ModeConfigurations.json` and `Assertions.json` in `~/Library/DoNotDisturb/DB` (modes usable on this Mac, and the most recently started unexpired Focus record). This needs Full Disk Access for OmniWM; without it `focus_state.err` says so.
- **Runs** `/usr/bin/shortcuts list` (at startup, every 10 s, and before each switch) to see which `Focus: <name>` shortcuts exist.
- **Publishes** with `omniwmctl shell set`.
- **Listens** on `127.0.0.1` only, on a random port, with a random per-run token (sent as header `X-Focus-Token`; other requests get 403). It is published as `focus_ep`. POST endpoints:
  - `/switch` with body `{"name": "<mode name>" or "Off"}` (body limited to 2048 bytes): the name must be a known mode or `Off`. It runs `/usr/bin/shortcuts run "Focus: <name>"`, which **changes the Focus state of the Mac**. If that shortcut is missing, it runs the setup below instead.
  - `/setup`: generates the missing shortcuts and opens them.
- **Setup** writes one unsigned and one signed `.shortcut` file per missing shortcut under `~/Library/Caches/omniwm-focus-shortcuts/` (`Focus: <mode>` turns that mode on; `Focus: Off` turns off every listed mode), signs them with `shortcuts sign` (tries `-m people-who-know-me`, then `-m anyone`) and opens them with `/usr/bin/open`, so the Shortcuts app asks you to click **Add Shortcut** for each. For 5 minutes afterwards it refreshes the shortcut list every 3 s.
- No outgoing network calls.

## Needs

- Full Disk Access for OmniWM (to read `~/Library/DoNotDisturb/DB`).
- The Shortcuts app and the `shortcuts` command line tool; signing needs an Apple ID signed in.
- `omniwmctl`.

## Notes

- Modes whose `visibility` is non-zero (not available on this Mac, e.g. synced from another device) are left out.
- If an existing `Focus: Off` shortcut references a Focus that is not on this Mac, the helper reports that it is out of date and asks you to delete it in Shortcuts so it can be regenerated. It never edits or deletes shortcuts itself.
