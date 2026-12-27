# System stats

Two micro-meters (CPU, memory) in the trailing lane of the bar, with a full system popout.

![The system stats widget](preview.png)

![The system stats popout (host name blurred)](popout.png)

## What it shows
- Two thin vertical bars that fill with load. Color is `accent`, then `warning` at CPU ≥ 70 % / memory ≥ 85 %, then `error` at CPU ≥ 90 % / memory ≥ 95 %.
- The tooltip gives the exact CPU and memory percentages.
- On a vertical bar it shows a gauge glyph instead of the meters.
- Click opens the popout: host name, chip and uptime; CPU, GPU, memory and disk meters (with temperatures and memory pressure where available); a network graph with download, upload and totals; battery (only if the machine has one); model, OS version and displays.
- The popout bars turn to `warning` at 90 % or above, and a temperature above 90 °C turns red.
- Refreshes every 2 seconds.
- With multiple bar islands, the widget only appears on the island that matches the bar's island mode (`all` shows it everywhere).

## Notes
- Memory thresholds are higher than the CPU's on purpose, since memory sits high on macOS.
- The popout can be restyled by the theme (`look.systemStatsPanel`, `look.systemStatsSection`, `look.systemStatsWidth`); without those hooks it uses the default panel.
