# Music

An island component (views: compact, peek, expanded) showing the track playing in a media app, with transport controls.

## What it shows
- Compact: while playing, the artwork and an audio-reactive waveform on either side of the notch; while paused, "Paused" (or "Music" when no media app is available).
- Peek: play/pause button, track title and a seek slider.
- Expanded: artwork, title and artist, a seek slider with elapsed and total time, and previous / play-pause / next buttons.
- When no position is known it says "Live or position unavailable"; with no player, "Start playback in a media app".
- Dragging the slider seeks the track.

## Options
| Name | Type | Default | Meaning |
| --- | --- | --- | --- |
| `playingPriority` | number 0–100 | 50 | Island priority while playing |
| `pausedPriority` | number 0–100 | 2 | Island priority while paused |

## Needs
- Playback information and controls come from OmniWM's media data and `media` commands; no helper widget is needed.

## Notes
- Add it to the `island.components` list in `shell.luau` (this style lists it as `{ id = "music", widget = "devglass-nowplaying" }`).
- Higher priority wins the island's compact slot, so playing music outranks working agents (priority 10) but not an agent waiting on you (100) with the default options.
