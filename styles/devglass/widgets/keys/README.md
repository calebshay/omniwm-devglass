# Keys

An invisible widget (zero size) that forwards brightness key presses to OmniWM.

## What it shows
Nothing. It only handles a shell trigger named `brightness` with the value `up` or `down` and runs the matching `brightness up|down` command.

## Needs
- An external key mapper that calls the trigger, e.g. Karabiner-Elements running:
  `omniwmctl shell trigger keys brightness up` (or `down`).

## Notes
- OmniWM only accepts `brightness up|down` from inside a widget, which is why this bridge exists.
- Volume keys do not need it: the code comment says to use `omniwmctl command volume-up|volume-down|volume-mute` directly.
- In the shipped `shell.luau` it is the last entry of the `leading` lane.
