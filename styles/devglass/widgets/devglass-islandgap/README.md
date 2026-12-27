# Island gap

An invisible spacer in the center lane that keeps the following widget clear of the compact island.

## What it shows
Nothing. It renders an empty box whose width follows the island's compact-wing layout settings, and animates when they change. On displays without a notch it has zero size.

## Needs
- `devglass-island-data`, which publishes the display geometry used to detect the notch.

## Notes
- Place it after `devglass-rpill` in the center lane (as in the shipped `shell.luau`: `devglass-rpill`, `devglass-islandgap`).
- Lane widths clamp at 0; any extra tightening is handled by `devglass-rpill`'s own offset.
