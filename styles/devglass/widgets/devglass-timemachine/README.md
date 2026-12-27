# Time Machine

An optional bar widget that mirrors the macOS Time Machine menu item, with a popout laid out like its menu.

![The Time Machine widget](preview.png) ![While a backup runs](preview-running.png)

![The Time Machine popout](popout.png)

![The popout part way through a backup](popout-running.png)

## What it shows
- Bar icon: a clock-arrow symbol. Accent colour (with a percentage) while a backup runs; a warning icon when there is an error, no backup yet, or the newest backup is more than 3 days old. Dimmed when no data is available.
- Popout status: "Latest Backup: Today at …" (or Yesterday / a date), or the backup progress while one runs (bytes copied of total, time remaining, a progress bar, the destination), or phase text such as "Connecting to backup disk…".
- A hint when the last backup is over 3 days old, "Automatic backups are off" when applicable, and a "Last action failed" line when an action errors.
- Menu rows: Back Up Now (becomes Stop Backing Up while running), Browse Time Machine Backups, Open Time Machine Settings….

## Options
None.

## Needs
- The `devglass-timemachine-data` widget, in a bar lane, supplies the status and the local endpoint the menu rows call.
- Capability: network to `127.0.0.1`.
- Time Machine and `tmutil` (see the style README).

## Notes
- Not placed in the bar by default; add `devglass-timemachine` and `devglass-timemachine-data` to a lane in your `shell.luau`.
- Data older than 90 seconds is treated as missing (the provider is not running), which dims the icon and disables the menu rows.
