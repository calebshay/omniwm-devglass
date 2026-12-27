# Devglass

Liquid-glass full-width bar and notch island for developers: monospace type, cool slate and cyan, GitHub PRs and coding agents up front.

## Previews

![The bar](previews/bar.jpg)

![The expanded island](previews/island.jpg)

## What it changes

A full-width, transparent bar made of glass capsules, with a notch island in the middle. The bar shows workspaces (with a badge for Herdr agents waiting on you or working), GitHub pull requests, scratchpads, Focus mode, system stats and the usual status items. The island is a fork of Lake's: it plays music, shows GitHub alerts, upcoming meetings from your calendar, a timer, and the state of coding agents running in Herdr. Popouts share one glass look.

Some widgets are optional and are not placed in the bar by default. To use Tailscale, add both `devglass-tailscale-data` and `devglass-tailscale` to a lane in your `shell.luau`; for Time Machine add `devglass-timemachine-data` and `devglass-timemachine`. The `-data` widget supplies the state and the other one draws it, so one without the other shows nothing. `devglass-scratchpad-reveal` is optional too: it needs a window rule that parks the Google Meet picture-in-picture window in a scratchpad (see its README).

## Controls and commands

- Click the island to expand it, hover for a preview, Escape or an outside click to close it.
- Pill sheen: `sheen`, `sheenStrength`, `sheenBands`, `sheenAngle` and `sheenSpeed` on `devglass-lpill` and `devglass-rpill`.
- Audio visualizer: `visualizer` on `devglass-lpill` (needs System Audio Recording permission), with `vizColor`, `vizTrail`, `vizGain`, `vizColumnWidth`, `vizOrder`, `vizLook` and `vizLeftOffset`.
- Meetings, Timer, GitHub alerts, Music and Agents have their own options in the island's settings.

### What each widget needs

| Widget | Needs |
| --- | --- |
| `devglass-github-data`, `devglass-github-prs`, `devglass-github-alerts` | The [GitHub CLI](https://cli.github.com) signed in with `gh auth login` |
| `devglass-island-data`, `devglass-agents` | Herdr (optional): without it the agent counts and click-through are skipped |
| `devglass-meetings` | Calendar access for OmniWM |
| `devglass-energy-data` | Nothing extra: it feeds the apps-using-energy list in the battery popout |
| `devglass-focus-data`, `devglass-focus` | Full Disk Access for OmniWM: Focus mode is read from macOS files that have no public API |
| `devglass-tailscale-data`, `devglass-tailscale` | The Tailscale CLI |
| `devglass-timemachine-data`, `devglass-timemachine` | Time Machine (`tmutil`) |

### Programs

Widgets ending in `-data`, plus `devglass-scratchpad-reveal` and `devglass-timer` (which plays the alarm sound), ship a small Python helper (`provider.py`) that OmniWM runs. The helpers run local commands, read local files, or serve a loopback endpoint on `127.0.0.1` for the widget's own buttons. The GitHub helper runs your signed-in `gh` CLI, which contacts GitHub. Read them before approving; OmniWM asks again for every version.

### Shared libraries

The style ships its own copies of `lib/look`, `lib/glass`, `lib/sheen`, `lib/lake/*` and a few others. A few modules it requires (`lib/actions`, `lib/skin`, `lib/calendar`) are not in the package. OmniWM resolves a missing library from its bundled Default style, so they are not needed here.

## Credits and licences

GPL-2.0-only, see [LICENSE](../../LICENSE).

Design credits: the Timer follows the design of the timer in [Atoll](https://github.com/Ebullioscopic/Atoll) by Ebullioscopic, and the GitHub pull requests widget is inspired by [PullBar](https://github.com/menubar-apps/PullBar) by menubar-apps. Neither project's code is used.

Derived from the [Lake](https://github.com/OmniNull/OmniWM/tree/main/styles/lake) style by OmniNull, GPL-2.0-only. The island root, `lib/lake/` and several widgets started as Lake's files and carry its licence.
