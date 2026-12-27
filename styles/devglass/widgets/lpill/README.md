# Left pill

A glass capsule drawn behind the leading lane of the bar, running from the screen edge to the notch.

![The left pill with the Apple menu and workspaces](preview.png)

## What it shows
- A frosted glass body with an optional animated pearlescent sheen (shader overlay). It has no click or hover actions.
- On a notched display the pill stretches from the screen edge to just short of the notch. The notch position comes from the real display geometry.
- On a display without a notch, one pill spans the whole bar width.
- When the island's compact wings change, the pill slides to match.
- It is drawn first in the lane so every widget after it sits on top. In the shipped `shell.luau` it is the first entry of `leading`.

## Options
| Name | Type | Default | Meaning |
|---|---|---|---|
| `sheen` | boolean | `true` | Sheen overlay on/off |
| `sheenStrength` | number | `55` | Sheen strength in % (0–100) |
| `sheenBands` | number | `2` | Number of sheen bands (1–6) |
| `sheenAngle` | number | `15` | Sheen angle in degrees (-90–90) |
| `sheenSpeed` | number | `15` | Animation speed (0–100); `0` is static |

## Needs
- `island-data`, which publishes the display geometry the pill reads (via `lib/lake/display`).

## Notes
- If no display width is known on a non-notched display, the widget renders nothing.
- Sheen options can be set per widget under `widgets` in `shell.luau`, e.g. `lpill = { sheenSpeed = 0 }`.
