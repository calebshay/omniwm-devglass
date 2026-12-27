# Clock

The date and time pill in the trailing lane of the bar, with a calendar popout.

![The clock widget](preview.png)

![The calendar popout (event details blurred)](popout.png)

## What it shows
- Date (in the secondary colour) followed by the time. The widget re-renders every second, so `%S` ticks.
- Click opens the popout: a calendar by default, or a strftime cheat sheet with live examples when `formatHelp` is on.
- On a vertical bar it shows hour, minute and (when the system clock uses it) am/pm stacked, with an optional calendar glyph.
- An empty time format follows the system clock (12/24h, locale). An invalid format falls back to the default.
- Formats use `os.date` plus these expansions: `%e %k %l %P %F %T %D %R` and the `%-x` no-padding flag (e.g. `%-d`).

## Options
| Name | Type | Default | Meaning |
|---|---|---|---|
| `date` | boolean | `true` | Show the date |
| `icon` | boolean | `false` | Show a calendar icon |
| `dateFormat` | string (max 64) | `%a, %b %-d` | strftime format for the date |
| `timeFormat` | string (max 64) | empty | strftime format for the time; empty = system clock |
| `formatHelp` | boolean | `false` | Replace the calendar popout with the format reference |

## Notes
- The theme may supply its own click behaviour (`look.clockClick`); in that case left click does that and right click opens the popout.
- Turn `formatHelp` off again to get the calendar back.
