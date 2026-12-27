# Devglass

Liquid-glass full-width bar and notch island for developers: monospace type, cool slate and cyan, GitHub PRs and coding agents up front.

## Previews

![The bar](previews/bar.jpg)

![The expanded island](previews/island.jpg)

## What it changes

A full-width, transparent bar made of glass capsules, with a notch island in the middle. The bar shows workspaces (with a badge for Herdr agents waiting on you or working), GitHub pull requests, the git branch of the focused window, scratchpads, Focus mode, system stats and the usual status items. The island is a fork of Lake's: it plays music, shows volume and brightness, GitHub alerts, upcoming meetings from your calendar, and the state of coding agents running in Herdr. Popouts share one glass look.

Some widgets are optional and are not placed in the bar by default. Add `tailscale` and `timemachine` to a lane in your `shell.luau` to use them.

## Controls and commands

- Click the island to expand it, hover for a preview, Escape or an outside click to close it.
- Pill sheen: `sheen`, `sheenStrength`, `sheenBands`, `sheenAngle` and `sheenSpeed` on `lpill` and `rpill`.
- Meetings, GitHub alerts, Music and Agents have their own options in the island's settings.

### What each widget needs

| Widget | Needs |
| --- | --- |
| `github-data`, `github-prs`, `github-alerts` | The [GitHub CLI](https://cli.github.com) signed in with `gh auth login` |
| `git-data`, `gitbranch` | `git` |
| `island-data`, `agents` | Herdr (optional): without it the agent counts and click-through are skipped |
| `meetings` | Calendar access for OmniWM |
| `focus-data`, `focus` | Full Disk Access for OmniWM: Focus mode is read from macOS files that have no public API |
| `tailscale-data`, `tailscale` | The Tailscale CLI |
| `timemachine-data`, `timemachine` | Time Machine (`tmutil`) |

### Programs

Widgets ending in `-data`, plus `island-data` and `scratchpad-reveal`, ship a small Python helper (`provider.py`) that OmniWM runs. The helpers only run local commands, read local files, or serve a loopback endpoint on `127.0.0.1` for the widget's own buttons. Read them before approving; OmniWM asks again for every version.

## Credits and licences

GPL-2.0-only, see [LICENSE](../../LICENSE).

Derived from the [Lake](https://github.com/OmniNull/OmniWM/tree/main/styles/lake) style by OmniNull, GPL-2.0-only. The island root, `lib/lake/` and several widgets started as Lake's files and carry its licence.
