-- Invisible spacer in the center lane, after devglass-rpill: keeps the branch indicator clear of the compact
-- island, which extends `wing` points past each side of the notch (island settings, via lib/lake/layout.luau).
local layout = require("../lib/lake/layout")
local display = require("../lib/lake/display")
local glide = require("../lib/lake/motion").shape.compact

function render(ctx: Context)
    if not display.forBar(ctx).notch then
        return ui.box{ w = 0, h = 0 }
    end
    local spacer = layout.rightSpacing(layout.fromVars(ctx))
    return ui.box{ w = spacer, h = 1, animate = glide } -- lane widths clamp at 0; rpill's dx covers any tightening beyond that
end
