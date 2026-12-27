# Timer

An island component (views: compact, peek, expanded) with one timer at a time, in the spirit of the timers in other notch apps.

![The expanded view](expanded.png)

![The wings while a timer runs](wings.png)

![The peek](peek.png)

## What it shows
- Compact (the wings): a progress ring in the timer's colour on the left and the remaining time on the right. The ring turns grey while paused and red with "Done" when the time is up. Idle, it shows a timer icon and "Timer" at the lowest priority.
- Peek (hover): the timer's name in its colour, the time it ends ("ends 3:41 PM"), and a thin progress bar. Paused and finished timers say so.
- Expanded: on the left, hour, minute and second digits with up and down steppers and Start and Reset buttons. On the right, three presets, each with a colour dot, name and duration; click one to start it. While a timer runs the left side becomes a countdown ring with Pause or Resume and Cancel. When it finishes, Restart and Dismiss.
- Finish: the island peeks "<name> done" for `alertSeconds`, plays an alarm sound, and the wings stay red until you open the island. Opening the island, dismissing or cancelling the timer stops the sound.
- The wings and the peek have no buttons: a click there expands the island, so every control is in the expanded view.

## Options
| Name | Type | Default | Meaning |
| --- | --- | --- | --- |
| `idlePriority` | number 0–100 | 1 | Priority when no timer is active |
| `runningPriority` | number 0–100 | 60 | Priority while running or paused (Music playing is 50) |
| `alertSeconds` | number 2–10 | 8 | How long the finish alert stays |
| `sound` | choice | Glass | Alarm sound: one of the macOS system sounds (Glass, Ping, Hero, Submarine, Funk, Blow, Bottle, Frog, Morse, Pop, Purr, Sosumi, Tink, Basso), or None |
| `repeats` | number 1–5 | 2 | How many times the sound plays |
| `preset1Name`, `preset1Minutes`, `preset1Color` | string, number 1–180, string | Focus, 25, `#fb923c` | First preset |
| `preset2Name`, `preset2Minutes`, `preset2Color` | string, number 1–180, string | Break, 5, `#4ade80` | Second preset |
| `preset3Name`, `preset3Minutes`, `preset3Color` | string, number 1–180, string | Deep Work, 45, `#c084fc` | Third preset |

## Credits
- The design (the hour, minute and second setter with Start and Reset, the preset list with Focus, Break and Deep Work, and the ring-and-countdown running state) follows the timer in [Atoll](https://github.com/Ebullioscopic/Atoll) by Ebullioscopic ([getatoll.app](https://getatoll.app)). This is an independent implementation for OmniWM; no Atoll code was used.

## Needs
- Approval of the small helper program `provider.py`, which plays the alarm. Without approval, or with `sound` set to None, the timer works but is silent.

## Program
- `provider.py` talks to OmniWM over JSON Lines on stdin and stdout, and exits when stdin closes.
- Action `play` (`sound`, `count`) runs `/usr/bin/afplay` on `/System/Library/Sounds/<sound>.aiff`. The sound must be one of the fixed names above, and `count` is limited to 5. Action `stop` ends a sound that is still playing.
- It runs no other command, reads and writes no files, uses no network and listens on no port.

## Notes
- The timer is kept in OmniWM's store, so a running or paused timer survives a restart. A timer that ended while OmniWM was closed shows "Done" on launch without a new alert.
- The alarm only sounds while OmniWM is running, like the visual alert; a timer that ended while OmniWM was closed shows "Done" without a sound.
- Only one timer runs at a time; starting another replaces it.
- To give the timer the main wings (not the side pill) when you also pin other components there, add `"timer:main"` to `regions` in the `devglass-island` settings.
