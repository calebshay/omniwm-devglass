local foreground = "#ffffff"
local secondary = "#a1a1aa"
local motion = require("./motion")

-- Icon on the left of the notch, text on the right: both sides get the same width, so the row stays centered on
-- the notch and the text never slides under it (the compact island is notch + 140 wide: 70 on each side).
local function compact(ctx, icon, text, color)
    local props = ctx.view.props or {}
    if props.hidden then return ui.box{ w = 0, h = 0 } end -- compactWings off: nothing beside the notch
    local wing = if props.secondary then 36 else 70
    local gap = props.notchGap or 0
    -- When the island is wider than the row (peek is 380), OmniWM left-aligns it: pad both sides equally.
    local slack = math.max(0, (ctx.view.w or 0) - (wing * 2 + gap)) / 2
    return ui.row{ gap = 0,
        ui.box{ w = math.max(0.1, slack), h = 1 },
        ui.stack{ w = wing, h = 20, ui.symbol{ name = icon, size = 15, color = color or foreground } },
        ui.box{ w = gap, h = 1 },
        ui.stack{ w = wing, h = 20, ui.text{ text = text, size = 11, weight = "semibold", color = foreground, maxWidth = wing - 6 } },
        ui.box{ w = math.max(0.1, slack), h = 1 } }
end

local function button(symbol, action)
    -- A stack, not a box: a box left-aligns its child, which put the icon off-center in the hover area.
    return ui.stack{ w = 36, h = 32, radius = 10, hover = "#ffffff22", onClick = action,
        pressScale = 0.94, pressFill = "#ffffff30", pressAnimate = motion.feedback,
        ui.symbol{ name = symbol, size = 16, color = foreground } }
end

return table.freeze({ compact = compact, button = button, foreground = foreground, secondary = secondary })
