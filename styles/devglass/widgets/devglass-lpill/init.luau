-- Left-hand glass pill: the first widget of the leading lane. It paints a glass body from the screen
-- edge to the notch, underneath every widget that follows it in the lane.
-- Points from the screen edge to the notch come from the real display geometry (lib/lake/display: published by
-- devglass-island-data from `omniwmctl query displays`), so any notched panel or resolution lines up.
local sheen = require("../lib/sheen")
local sheenAsset = omniwm.asset("@self/sheen.metal")
local display = require("../lib/lake/display")
local LEFT_INSET = 8
local NOTCH_GAP = 5 -- the glass body's own clearance from the notch edge (wings off); leaves room for the glow
local WING_GAP = -3 -- with the wings on it ends flush with the island capsule instead (a hair short, so the glow is not cut off), like rpill
local layout = require("../lib/lake/layout")
local spectrum = require("../lib/lake/spectrum")
local glide = require("../lib/lake/motion").shape.compact -- the pill slides when the compact wings are toggled

-- Displays without a notch (external monitors) get one pill spanning the whole bar, behind both lanes.

function render(ctx: Context)
    local height = math.max(16, ctx.data.bar.style.height - 4)
    local width
    local geo = display.forBar(ctx)
    if geo.notch then
        -- The right side is held off the notch by the center lane's padding (layout.LANE_PAD) even with no wing and no
        -- spacer, so this pill stops at least that far short as well; that keeps the two gaps equal. Tightening pulls it in.
        local wing, tighten = layout.fromVars(ctx)
        width = geo.left - LEFT_INSET - ((if wing > 0 then WING_GAP else NOTCH_GAP) + math.max(layout.LANE_PAD, wing) - tighten)
    else
        local full = geo.width
        if not full then
            return ui.box{ w = 0, h = 0 }
        end
        width = full - LEFT_INSET
    end
    local children = {
        ui.glass{ key = "lpill", blend = 10, blurRadius = 10, saturation = 1.5, fill = "foreground/0.07", shadowRadius = 4,
            align = "leading", w = width, h = height, animate = glide,
            ui.shape{ key = "lpill-shape", w = width, h = height, radius = height / 2, animate = glide } },
    }
    -- sheen.overlay and the visualizer layer return nil when off; a nil inside a table constructor would drop what follows.
    local overlay = sheen.overlay(ctx, sheenAsset, "lpill-sheen", width, height)
    if overlay then children[#children + 1] = overlay end
    local layer = if geo.notch then spectrum.layer(ctx, width, height) else nil -- audio visualizer (setting; notched displays only)
    for _, element in layer or {} do children[#children + 1] = element end
    return ui.stack{ w = 1, h = height, align = "leading", table.unpack(children) }
end
