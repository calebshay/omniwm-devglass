# Focus

A bar widget that shows the active macOS Focus and opens a popout to switch it.

![The Focus widget](preview.png)

![The Focus popout](popout.png)

## What it shows
- Bar icon: one symbol per Focus (briefcase for Work, moon for Do Not Disturb, and so on; unknown Focus modes fall back to the symbol macOS reports, then a moon). Accent colour while a Focus is on, dimmed when none is on, warning colour when the state cannot be read. The tooltip names the Focus (or the error).
- Popout: one row per Focus mode with a checkmark on the active one, and a "Turn off Focus" row while one is active. Click a row to switch.
- A mode that has no matching Shortcut is dimmed ("needs a shortcut: click to set up"). A "Set up Focus shortcuts" row appears while any are missing; it creates them and opens them in Shortcuts, which asks you to add each.
- Messages from the helper are shown under the list; setup hints disappear after two minutes.

Switching runs a Shortcut named `Focus: <name>` (or `Focus: Off`) through the helper.

## Options
None.

## Needs
- The `devglass-focus-data` widget, in a bar lane, supplies the state and the local endpoint. Without it the popout says "No data yet".
- Capability: network to `127.0.0.1` (the helper's loopback endpoint).
- Full Disk Access for OmniWM, so Focus can be read (see the style README).

## Notes
- Scripting: `omniwmctl shell trigger focus switch "<Focus name>"` (or `"Off"`), and `omniwmctl shell trigger focus toggle "<Focus name>"`, which turns it off when it is already the active Focus.
- If switching fails with a network message, allow localhost access in OmniWM's Network & Permissions settings.
