# GitHub data

Data helper (no UI) that publishes pull-request lists and review/CI alerts from GitHub for any widget. It is consumed by the `devglass-github-prs` widget (lists, check details) and the `devglass-github-alerts` widget (alerts).

## What it publishes

| Variable | Shape | Meaning |
| --- | --- | --- |
| `github_meta` | `{"ts", "queries": [{"key","title"}], "err"?}` | Poll time, the configured queries, and the last error if any. |
| `github_q_<key>` | `{"key","title","total","ts","items": [...]}` | One per query (`<key>` is a slug of the title). `total` is the full count; `items` keeps as many as fit in the 4096-byte variable limit. Item keys: `t` title, `r` owner/repo, `n` number, `d` draft, `u` updated (epoch), `ci` CI rollup state, `rv` review decision, `a` author, `ad`/`de` lines added/deleted, `ap` approvals, `cr` changes requested, `ck` one character per check (`s` passed, `f` failed, `p` pending, `n` skipped), `x` id of the details variable. |
| `github_ck_<id>` | `{"g": [[app, [[check name, state], ...]], ...], "m"?}` | Check details of one listed pull request; `m` counts checks left out to fit. |
| `github_alerts` | `{"seq","rev","fail","items","open"}` | Events for queries with `alerts` set: a PR newly appearing in a `review` query, or a PR in a `ci` query turning failing; `open` lists PRs that currently need attention. |

Update: one poll every 120 s by default (`interval` in the config, minimum 30 s). Variables are only rewritten when their content changes; variables of removed queries or PRs are unset.

## Program

- Runs `gh api graphql` once per poll, carrying every query (read-only search of pull requests: title, repo, number, author, review and check state, line counts). It uses the `gh` CLI's own login; no token is stored in this config.
- Between polls, runs `gh api /notifications?per_page=1 --include` (a GET with `If-None-Match`) at least every 60 s (longer if GitHub's `X-Poll-Interval` says so). A changed ETag brings the next poll forward, but never closer than 15 s to the previous one. Nothing is marked read or modified on GitHub.
- Reads `github-data.toml` (`interval` and an array of `[[queries]]` tables with `title`, `search`, optional `alerts` = `"review"` and/or `"ci"`; at most 10 queries) from three folders above this widget's own folder. With the style installed as `<OmniWM config>/shell/devglass/widgets/devglass-github-data/`, that is `<OmniWM config>/shell/github-data.toml`, next to your `shell/shell.luau` (not directly in the config folder, as the provider's own comments suggest). It is re-read on every poll and when its modification time changes. Without the file, or on Python older than 3.11 (no `tomllib`), built-in queries are used: review requested, authored by me, assigned to me (all `draft:false`, using `@me`). Searches are always restricted to `is:pr`, and to `is:open` unless the query sets a state.
- Publishes with `omniwmctl shell set` (and `shell unset` for stale variables).
- Writes `~/Library/Caches/omniwm-github/state.json` (event history and PR baseline, so a restart does not re-announce things). If that file does not exist, it reads the `pr` entry of `~/Library/Caches/omniwm-island/state.json` once.
- No local port is opened. Outgoing traffic is only what `gh` sends to GitHub.

## Needs

- GitHub CLI `gh`, logged in (`gh auth login`); otherwise `github_meta.err` says so.
- `omniwmctl`.
- Python 3.11+ to use `github-data.toml`.
