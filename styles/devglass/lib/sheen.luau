-- Shared pearlescent sheen overlay for the glass pills. Per-widget options live in each pill's settings.luau:
-- sheen (on/off), sheenStrength (0-100 %), sheenBands (1-6), sheenAngle (-90..90 degrees), sheenSpeed (0-100, hundredths of a cycle/sec; 0 = static).
local sheen = {}

local function number(value, default)
    return tonumber(value) or default
end

-- Returns the shader element, or nil when the sheen is switched off.
function sheen.overlay(ctx: Context, asset, key: string, width: number, height: number)
    local s = ctx.data.settings or {}
    if s.sheen == false then
        return nil
    end
    local speed = math.max(0, number(s.sheenSpeed, 15)) / 100
    return ui.shader{ key = key, source = asset, align = "leading", w = width, h = height,
        values = { number(s.sheenStrength, 55) / 100, number(s.sheenBands, 2), number(s.sheenAngle, 15), speed },
        fps = if speed > 0 then 30 else 0 }
end

return sheen
