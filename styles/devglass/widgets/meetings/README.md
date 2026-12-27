# Meetings

An island component (views: compact, peek, expanded) showing your next calendar event and the upcoming agenda.

## What it shows
- Compact: a countdown ("12m", "Now") or start time of the next timed event today; "Clear" when nothing is left today. The text turns blue, amber, orange then red as the start approaches.
- Side pill: starting `pillMinutes` before an event (and for 5 minutes after it starts) the island keeps this component in the side pill with the countdown.
- Peek: opens once per event, `leadMinutes` before it starts, showing the title, time and location (web links are not shown as location).
- Expanded: a summary ("N left today · N upcoming") and the agenda with a colour bar per calendar, time and subtitle. Clicking a row opens the event in Calendar. Shows at most 8 rows, fewer if height is short.
- Without calendar access, the expanded view offers "Allow Calendar Access" or "Open Calendar Privacy Settings".

## Options
| Name | Type | Default | Meaning |
| --- | --- | --- | --- |
| `pillMinutes` | number 1–30 | 10 | Side pill this many minutes before the start |
| `idlePriority` | number 0–100 | 3 | Priority otherwise |
| `leadMinutes` | number 1–30 | 5 | Peek this many minutes before the start |
| `alertSeconds` | number 2–10 | 6 | How long the alert stays |

## Needs
- Calendar access for OmniWM; events come from OmniWM's calendar data.

## Notes
- All calendars in Calendar.app are used; all-day events are skipped.
