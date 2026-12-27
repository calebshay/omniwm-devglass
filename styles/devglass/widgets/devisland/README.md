# Dev Island

The island root of the devglass style: the notch island that hosts the island components (music, volume and brightness, GitHub alerts, meetings, agents) in compact, peek and expanded views.

## What it shows
- Compact: the highest-priority component in a wing beside the notch, and a second component in a small side pill.
- Peek: hovering (or an alert from a component) opens a preview of the top component.
- Expanded: tabs for the components on the left of the notch and a "Widgets" button on the right that opens the island's settings. Left/right arrow keys step between components, Escape or an outside click collapses.
- With `compactWings` off, the island at rest is only the physical notch and hover does nothing; click and alerts still open it.
- Components are listed in the `island.components` table in `shell.luau`.

## Options
| Name | Type | Default | Meaning |
| --- | --- | --- | --- |
| `width` | number 380–640 | 520 | Expanded width |
| `radius` | number 16–40 | 28 | Expanded corner radius |
| `hoverPreview` | boolean | true | Peek on hover |
| `hoverDelay` | number 0.06–0.5 | 0.16 | Hover delay |
| `hoverGrace` | number 0–0.4 | 0.12 | Grace time after the pointer leaves |
| `springResponse` | number 0.1–0.8 | 0.38 | Expansion spring response |
| `springBounce` | number 0–0.6 | 0.18 | Expansion spring bounce |
| `regions` | strings | none | Per-component placement, entries like `levels:expanded` (regions: `auto`, `main`, `side`, `expanded`) |
| `compactWings` | boolean | true | Off means the island is only the notch at rest |
| `pillTighten` | number 0–40 | 0 | With wings off, how far the bar pills reach toward the notch |
| `appearance` | `solid` or `translucent` | `solid` | Island background |
| `backgroundColor` | string | `#000000` | Solid background colour |
| `highlightColor` | string | `#ffffff22` | Selected tab colour |
| `clickTarget` | string | `toggle` | Click action |
| `rightClickTarget` | string | `settings` | Right-click action |
| `swipeTarget` | string | `collapse` | Swipe action |
| `swipeDirection` | `up`, `down`, `left`, `right` | `up` | Swipe direction |
| `swipeSource` | `both`, `pointer`, `scroll` | `both` | Swipe input |
| `swipeDistance` | number 10–160 | 40 | Swipe distance |

Click, right-click and swipe targets accept `none`, `collapse`, `toggle`, `expand`, `settings`, `next`, `previous`, or a component id.

## Needs
- Capability: network to `127.0.0.1`, to tell the `island-data` helper how far the expanded island reaches so the bar pills make room.
- `island-data` in a bar lane (it publishes the endpoint the island reports to).

## Notes
- Right-click opens the island's settings by default (`rightClickTarget`).
