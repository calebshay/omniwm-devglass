# Scratchpad reveal

Data helper (no UI) that opens an OmniWM scratchpad slot when a Google Meet picture-in-picture window is parked in it. It publishes no shell variables and has no consumers.

## What it publishes

Nothing.

## Program

Polls 4 times a second; it exits when its stdin closes.

- Runs `omniwmctl query windows --bundle-id com.google.Chrome --format json` and picks windows that are in a scratchpad slot and whose title starts with `Meet - `.
- Windows that exist when the provider starts are only recorded and left alone.
- For a newly seen matching window that is hidden because of its scratchpad slot, runs `omniwmctl command scratchpad toggle <slot>` to reveal it, then `omniwmctl window focus <previously focused window>` to hand focus back. Each window is revealed once, so parking it again by hand sticks.
- While a matching window exists, runs `omniwmctl query windows --focused --format json` to remember the last focused non-PiP window. When a PiP window disappears, it runs `omniwmctl window focus <that window>`.
- This changes window visibility and focus. It reads and writes no files, uses no network and listens on no port.

## Needs

- `omniwmctl`.
- A window rule that puts the Meet window in a scratchpad slot, for example (from the provider's comments): `omniwmctl rule add --bundle-id com.google.Chrome --title-regex '^Meet - ' --scratchpad 3`.
- Chrome as the Meet window's app.

## Notes

- The bundle id (`com.google.Chrome`) and title pattern are constants in `provider.py`.
