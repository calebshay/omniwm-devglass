# Git Branch

A bar widget showing the git branch of the focused Ghostty terminal.

## What it shows
- A branch icon and the branch name (shortened to 28 characters with an ellipsis).
- A warning-coloured dot when there are uncommitted changes, and `↑n ↓n` for commits ahead and behind.
- The tooltip lists the repository name, branch, a path when available, and a summary such as "2 changed, 1 ahead" or "clean".
- The icon is accent coloured while Ghostty is the frontmost app; otherwise the whole widget is dimmed and the tooltip says "(Ghostty is not focused)".
- Hidden entirely when there is no data or the folder is not in a git repository. If git reports an error, a warning icon is shown with the error as its tooltip.

## Options
None.

## Needs
- The `git-data` widget, in a bar lane, supplies the state.
- `git` (see the style README).

## Notes
- It follows the focused Ghostty terminal specifically; other terminals are not tracked by this code.
- It does not open anything when clicked.
