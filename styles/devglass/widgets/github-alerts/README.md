# GitHub Alerts

An island component (views: compact, peek, expanded) that alerts you when a pull request asks for your review or when CI on one of your pull requests turns failing.

## What it shows
- Compact: "N failing" (red), otherwise "N to review" (blue), otherwise "PRs clear" (green). Before data arrives it shows "PRs".
- Peek: the newest event with its pull request title, repo and number. It opens by itself when a new event arrives; the first value seen after a reload is only a baseline.
- Expanded: a summary ("N to review · N failing") and the recent events with age; clicking a row opens the pull request on GitHub. "Nothing needs you" when empty. The number of rows depends on the available height (at most 5).

## Options
| Name | Type | Default | Meaning |
| --- | --- | --- | --- |
| `priority` | number 0–100 | 0 | Compact priority |
| `alertSeconds` | number 2–10 | 5 | How long the alert peek stays |

## Needs
- The `github-data` widget, in a bar lane, supplies the events (shell var `github_alerts`).
- The GitHub CLI signed in with `gh auth login` (used by `github-data`).

## Notes
- Events come only from queries in `github-data.toml` that have `alerts` set, per the `github-data` provider.
- Without `github-data` the expanded view says "No GitHub data: add the github-data item to a bar lane".
