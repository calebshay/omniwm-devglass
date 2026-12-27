# Volume & Brightness

An island component (views: compact, peek, expanded) that flashes a level bar when the volume or brightness changes.

## What it shows
- Compact: the icon and percentage of whichever changed last (speaker icon changes with level; "Muted" when muted; a sun for brightness).
- Peek: icon and a level bar. It opens as an alert when the volume or mute state changes.
- Expanded: a volume bar with its percentage and, when brightness is available, a brightness bar.
- The first value seen after a reload is only a baseline, so nothing flashes at startup.
- Brightness changes only raise the HUD when they follow a brightness key press, so automatic (ambient light) changes stay silent.

## Options
| Name | Type | Default | Meaning |
| --- | --- | --- | --- |
| `priority` | number 0–100 | 0 | Compact priority |
| `alertSeconds` | number 1–6 | 1.6 | How long the HUD stays |

## Needs
- Volume and brightness from OmniWM's data. The live brightness reading comes from the `island-data` helper (shell var `bright_level`), which should be in a bar lane.
- Brightness key detection reads a shell var `bright_key`, which something external must set; the code only mentions Karabiner as the source. Without it, brightness changes do not trigger the HUD.

## Notes
- macOS's own volume HUD still appears; this widget cannot suppress it.
- This style's `shell.luau` keeps it as an alert only: its `regions` entry is `levels:expanded`, so no permanent side pill is shown.
