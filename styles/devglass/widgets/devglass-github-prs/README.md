# GitHub PRs

A bar widget showing the number of pull requests in one query, with a popout listing every pull request from all configured queries.

![The GitHub pull requests widget](preview.png)

![The pull requests popout (titles, repos and authors blurred)](popout.png)

![The popout with the checks pane open](popout-checks.png)

## What it shows
- Bar: a pull-request icon and a count. Accent colour when the count is above zero, warning colour (and `!` for the bar query) when a query failed or no data exists, dimmed when the data is more than 10 minutes old.
- Popout: a card per query with its title and total, and a "failing" count when CI is failing. Each row shows CI state, title, repo and number, author, draft flag, approvals (or changes requested), lines added/removed, age and one dot per check. Clicking a row opens the pull request on GitHub.
- Clicking the CI icon or the check dots opens a side pane with that pull request's checks grouped by reporting app; click again or use the close button to hide it.
- Queries that fail show their error in their card. When a query has more results than fit, the card says how many are not shown.

## Options
| Name | Type | Default | Meaning |
| --- | --- | --- | --- |
| `bar` | string (max 60) | empty | Query shown in the bar, matched by its title or key from `github-data.toml`. Empty or unknown uses the first query. |

## Credits
- The idea of keeping your GitHub pull requests one glance away in the bar comes from [PullBar](https://github.com/menubar-apps/PullBar) by menubar-apps. This is an independent implementation for OmniWM; no PullBar code was used.

## Needs
- The `devglass-github-data` widget, in a bar lane, fetches the data. This widget makes no GitHub calls and needs no token itself.
- The GitHub CLI signed in with `gh auth login` (used by `devglass-github-data`).

## Notes
- The queries themselves are defined in `github-data.toml` in the OmniWM config folder, read by `devglass-github-data`.
- Each query's variable holds a limited number of items, so the list may be shorter than the total.
