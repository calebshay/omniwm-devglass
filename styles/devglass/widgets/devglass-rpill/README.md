# Right pill

A glass capsule that starts at the notch's right edge and runs to the screen edge, drawn behind the trailing lane.

![The right pill with the status items](preview.png)

## What it shows
- A frosted glass body with an optional animated pearlescent sheen (shader overlay). It has no click or hover actions.
- It only renders on notched displays; elsewhere it renders nothing (use `devglass-lpill`, which spans the whole bar there).
- Its offset and width follow the island's compact-wing settings and slide when the wings are toggled.

## Options
| Name | Type | Default | Meaning |
|---|---|---|---|
| `sheen` | boolean | `true` | Sheen overlay on/off |
| `sheenStrength` | number | `55` | Sheen strength in % (0–100) |
| `sheenBands` | number | `2` | Number of sheen bands (1–6) |
| `sheenAngle` | number | `15` | Sheen angle in degrees (-90–90) |
| `sheenSpeed` | number | `15` | Animation speed (0–100); `0` is static |

## Needs
- `devglass-island-data`, which publishes the display geometry the pill reads (via `lib/lake/display`).

## Notes
- It is meant for the center lane with the notch mode set to "right of notch" (the shipped `shell.luau` uses `fullWidthNotchMode = "rightOfNotch"` and lists it first in `center`).
- Put `devglass-islandgap` after it in the lane; the pill's anchor stays fixed and `devglass-islandgap` only keeps the next widget clear.
- Sheen options can be set per widget under `widgets` in `shell.luau`, e.g. `["devglass-rpill"] = { sheenStrength = 40, sheenSpeed = 0 }`.
