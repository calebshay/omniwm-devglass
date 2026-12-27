# Tailscale

An optional bar widget that shows whether the tailnet is up and opens a popout listing this machine and its peers.

![The Tailscale widget](preview.png)

![The Tailscale popout (peer details blurred)](popout.png)

## What it shows
- Bar icon: a network symbol, dimmed while Tailscale is not running. With an exit node active the icon changes to a shield and the node's name is shown in the accent colour. The tooltip gives the state ("Connected", "Tailscale is stopped", "Needs login", "Waiting for admin approval", errors).
- Popout header: the tailnet name, a button that opens the Tailscale admin console, the status line and a connect/disconnect switch.
- While running: an exit node selector (None plus every peer that offers to be one; with none it says so), then a list of this machine and every peer with an online dot, IP, OS and an "exit node" tag. The list scrolls when long.
- Health warnings from Tailscale and a "Last action failed" line are shown when present.
- Clicking a machine row copies its Tailscale IP.

## Options
None.

## Needs
- The `devglass-tailscale-data` widget, in a bar lane, supplies the status and the local endpoint used for connect/disconnect and exit-node changes.
- Capability: network to `127.0.0.1`.
- The Tailscale CLI (see the style README).

## Notes
- Not placed in the bar by default; add `devglass-tailscale` and `devglass-tailscale-data` to a lane in your `shell.luau`.
- A peer only appears as an exit node choice once it advertises itself (`tailscale set --advertise-exit-node`) and is approved in the admin console.
