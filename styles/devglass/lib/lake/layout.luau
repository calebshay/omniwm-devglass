-- Spacing of the compact island and the bar pills around the notch, from two island settings (devglass-island widget):
--   compactWings on = the compact island extends WING (70) points past each side of the notch: a capsule with an icon on
--                the left and text on the right. Off = the island is only the notch (invisible, nothing drawn beside it;
--                alerts, hover on the notch and clicks still open it) and the bar's pills take the room the wings reserved.
--   pillTighten  (wings off only) points the bar pills reach toward the notch beyond their default clearance (~30pt each side).
-- The island reads its own settings. The bar widgets (devglass-lpill, devglass-rpill, devglass-islandgap) are separate widgets and cannot see them, so
-- devglass-island-data/provider.py watches shell.luau for the two keys and publishes them as the shell var island_layout
-- ("<wing points>,<tighten>"), which fromVars reads. The defaults below must match the widget settings schema.
local WING = 70
local defaults = table.freeze({ compactWing = WING, pillTighten = 0 })
local LANE_PAD = 8 -- the center lane keeps this much padding before a widget that islandgap cannot remove

local function fromVars(ctx)
    local text = ctx.data.vars and ctx.data.vars.island_layout
    local wing, tighten = string.match(text or "", "^(%-?[%d%.]+),(%-?[%d%.]+)$")
    wing = math.max(0, tonumber(wing) or defaults.compactWing)
    -- Tightening pulls the pills toward the bare notch. With wings on they must stay clear of the capsule's edge instead.
    return wing, if wing > 0 then 0 else math.max(0, tonumber(tighten) or defaults.pillTighten)
end

-- devglass-islandgap's width, and the extra visual shift devglass-rpill needs when tightening more than the spacer can give.
local function rightSpacing(wing, tighten)
    local native = math.max(0, wing - LANE_PAD)
    return math.max(0, native - tighten), math.max(0, tighten - native - LANE_PAD)
end

return table.freeze({ WING = WING, defaults = defaults, fromVars = fromVars, rightSpacing = rightSpacing, LANE_PAD = LANE_PAD })
