# Agents

An island component (views: compact, peek, expanded) showing the state of coding agents running in Herdr.

## What it shows
- Compact: "N waiting" (amber), otherwise "N working" (green), otherwise "idle".
- Peek: opens as an alert when an agent finishes ("finished") or reports a status other than working or done ("needs you"), with the agent's name.
- Expanded: a summary ("N working · N waiting · N agents"), the running agents, then up to four recent events (finished / needs you), within the height available. Clicking a row asks Herdr to focus that agent's terminal.
- The first value seen after a reload is only a baseline, so old events do not alert.

## Options
| Name | Type | Default | Meaning |
| --- | --- | --- | --- |
| `waitingPriority` | number 0–100 | 100 | Priority when an agent waits on you |
| `workingPriority` | number 0–100 | 10 | Priority when agents are working |
| `idlePriority` | number 0–100 | 0 | Priority when idle |
| `alertSeconds` | number 2–10 | 4 | How long the alert stays |

## Needs
- The `devglass-island-data` widget, in a bar lane, supplies the agent state and the local endpoint used for click-through.
- Capability: network to `127.0.0.1`.
- Herdr, per the style README (without it the agent counts and click-through are skipped).

## Notes
- With the defaults, a waiting agent outranks playing music (priority 50), working agents outrank paused music but not playing music, and idle never wins the compact slot.
