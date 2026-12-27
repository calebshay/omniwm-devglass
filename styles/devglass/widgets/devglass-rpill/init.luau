-- EXPERIMENT: right-hand glass pill. Placed in the center lane with the notch mode set to
-- "right of notch", this widget starts at the notch's right edge and paints a glass body to the
-- right, underneath the trailing lane (which is drawn after the center lane).
-- Points from the notch to the screen edge come from the real display geometry (lib/lake/display: published by
-- devglass-island-data from `omniwmctl query displays`), so any notched panel or resolution lines up.
local sheen = require("../lib/sheen")
local sheenAsset = omniwm.asset("@self/sheen.metal")
local display = require("../lib/lake/display")
local INSET = 8 -- gap kept to the screen edge
local GLOW = 1.5 -- backs the pill off the island capsule by this much so the edge glow is not cut off
local NOTCH_GAP = 7 -- this widget starts this far past the notch edge
local layout = require("../lib/lake/layout")
local glide = require("../lib/lake/motion").shape.compact -- the pill slides when the compact wings are toggled

function render(ctx: Context)
    local geo = display.forBar(ctx)
    if not geo.notch then
        return ui.box{ w = 0, h = 0 }
    end
    local height = math.max(16, ctx.data.bar.style.height - 4)
    local wing, tighten = layout.fromVars(ctx)
    local spacer, shift = layout.rightSpacing(wing, tighten)
    -- devglass-islandgap now follows this widget (it only keeps the notch clear), so the pill's lane anchor never moves; the whole
    -- offset from the notch is this animated dx, and slides in step with the width.
    local offset = spacer - shift + GLOW
    -- Only the part of the tightening that is not a visual shift (dx, below) lengthens the pill; the shift already moves
    -- its far end left, so widening by it too would push the end into the screen edge.
    local width = geo.right - NOTCH_GAP - INSET - wing + (tighten - shift) + (if wing > 0 then layout.LANE_PAD else 0) - GLOW
    -- The center lane keeps padding before this widget that devglass-islandgap cannot remove, so tightening beyond what its spacer
    -- can give up is a visual shift (dx) of the whole pill.
    return ui.stack{ w = 1, h = height, align = "leading",
        ui.glass{ key = "rpill", blend = 10, blurRadius = 10, saturation = 1.5, fill = "foreground/0.07", shadowRadius = 4,
            align = "leading", dx = offset, w = width, h = height, animate = glide,
            ui.shape{ key = "rpill-shape", w = width, h = height, radius = height / 2, animate = glide } },
        ui.stack{ align = "leading", dx = offset, w = width, h = height, animate = glide,
            sheen.overlay(ctx, sheenAsset, "rpill-sheen", width, height) } }
end
