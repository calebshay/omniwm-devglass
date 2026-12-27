# Left pill

A glass capsule drawn behind the leading lane of the bar, running from the screen edge to the notch. It can also draw an
audio visualizer in the free space between your workspaces and the notch.

![The left pill with the Apple menu and workspaces](preview.png)

## What it shows
- A frosted glass body with an optional animated pearlescent sheen (shader overlay). It has no click or hover actions.
- On a notched display the pill stretches from the screen edge to just short of the notch. The notch position comes from the real display geometry.
- On a display without a notch, one pill spans the whole bar width.
- When the island's compact wings change, the pill slides to match.
- It is drawn first in the lane so every widget after it sits on top. In the shipped `shell.luau` it is the first entry of `leading`.
- Optional audio visualizer (below).

## Audio visualizer
Turn on `visualizer` and glass columns that follow whatever the Mac is playing fill the free room in the pill, from just after your
workspaces and scratchpads to the end of the pill. Nothing is drawn until audio plays, so the pill looks the same when it is silent.
The columns are glass shapes bound to the system audio spectrum. OmniWM updates them natively about 30 times a second, so the widget
does not re-render while music plays and it costs nothing when the option is off.

| Plain (default look) | With the falling trail |
|---|---|
| ![Accent columns](viz-default.png) | ![Accent columns with the falling trail behind](viz-trail.png) |

More configurations, all from the options below:

| Foreground color, trail on | Bass in the middle, trail on |
|---|---|
| ![White columns with a trail](viz-foreground.png) | ![Frequencies mirrored around the middle](viz-bass-middle.png) |

| Bars look, orange, gain 8 | Fine columns (width 2), purple, trail on |
|---|---|
| ![Separate orange bars](viz-bars.png) | ![Narrow purple columns](viz-fine.png) |

The right end follows the pill's own end, so it stays put as your windows change and follows the island wings on or off. The left start
is an estimate (see Notes), because a widget cannot read where its neighbours end.

## Options
| Name | Type | Default | Meaning |
|---|---|---|---|
| `sheen` | boolean | `true` | Sheen overlay on/off |
| `sheenStrength` | number | `55` | Sheen strength in % (0–100) |
| `sheenBands` | number | `2` | Number of sheen bands (1–6) |
| `sheenAngle` | number | `15` | Sheen angle in degrees (-90–90) |
| `sheenSpeed` | number | `15` | Animation speed (0–100); `0` is static |
| `visualizer` | boolean | `false` | Draw the audio visualizer |
| `vizColor` | choice | `accent` | `accent`, `foreground`, `green`, `orange`, `purple`, `pink` or `red` |
| `vizTrail` | boolean | `false` | A paler second layer behind the columns that follows the same bands with a slow spring, so it lingers after each loud moment |
| `vizGain` | number | `3` | Column height multiplier (0.5–10). Around 3 to 4 suits music; above 6 loud passages flatten out at the top |
| `vizColumnWidth` | number | `4` | Column width in points (2–10); the gap is about three quarters of it. At most 64 columns are drawn |
| `vizOrder` | choice | `low_to_high` | `low_to_high` (bass on the left), `high_to_low`, `bass_in_middle` or `bass_at_edges` |
| `vizLook` | choice | `smooth` | `smooth` blends the columns into one silhouette; `bars` keeps them as separate bars (use a higher gain) |
| `vizLeftOffset` | number | `133` | Points from the pill's left edge to where your workspaces strip starts; see Notes |

## Needs
- `devglass-island-data`, which publishes the display geometry the pill reads (via `lib/lake/display`).
- For the visualizer: macOS **System Audio Recording** permission for OmniWM, the same one per-app volume uses. macOS asks the first
  time the visualizer is shown. It needs no helper program.

## Notes
- If no display width is known on a non-notched display, the widget renders nothing.
- The visualizer switches itself off while macOS Low Power Mode is on (the pill is plain glass) and returns when it is turned off.
- The visualizer is drawn on notched displays only. On a display without a notch the pill spans the whole bar behind both lanes, so
  there is no end to anchor to.
- The columns start where the free room starts: `vizLeftOffset` + the width of the workspaces strip + the scratchpads. The strip and
  scratchpad widths are worked out from the bar's data using the bundled `workspaces` and Devglass `scratchpads` metrics, so they follow
  windows and extra scratchpads. `vizLeftOffset` covers everything else to the left of the strip (the Apple and app menu buttons and the
  gaps); 133 was calibrated on a 13-inch MacBook Air with both buttons shown. If the first column overlaps your last scratchpad icon,
  raise it; if there is a wide gap, lower it. The first and last columns ease down to nothing, so a small error hides a column or two
  rather than leaving a hard edge.
- The trail is not a peak-hold: shapes can only grow from their bottom edge and use a symmetric spring, so a literal "hold the maximum"
  cap is not available without re-rendering from `ctx.data.spectrum`, which updates only a few times a second.
- A glass layer takes one fill, so the columns share one color.
- Options can be set per widget under `widgets` in `shell.luau`, e.g. `["devglass-lpill"] = { visualizer = true, vizTrail = true, vizColor = "foreground" }`.
  Keep each key once: a later duplicate in the same block wins.
