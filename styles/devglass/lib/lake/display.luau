-- Per-display geometry for the bar pills (devglass-lpill, devglass-rpill, devglass-islandgap).
-- Bar widgets cannot see the island (ctx.data.island is nil for them) and ctx.data.system.displays carries only pixel
-- size and refresh rate, no names or notch. devglass-island-data/provider.py therefore publishes the real geometry from
-- `omniwmctl query displays` as the shell var display_geometry, JSON keyed by display id, uuid and name:
--   { ["display:1"] = { w = <frame width, points>, ns = <notch start, points from the left edge>, ne = <notch end> }, ... }
-- (ns/ne are absent on displays without a notch). forBar returns this bar's display as
--   { notch = boolean, width = number?, left = number?, right = number? }
-- left/right are the points from the screen edge to the notch edge. When the var is missing or does not list this display
-- (provider not started yet) it falls back to the original MacBook-panel assumptions below, so that display renders as before.
local NATIVE_W, NATIVE_NOTCH, FALLBACK_SIDE = 2560, 312.6, 755 -- 14" MacBook panel: pixels, notch width in pixels, last-resort side
local BUILT_IN = "Built-in Retina Display"
local NATIVE_ASPECT = 2560 / 1664

-- Legacy: points from the edge to the notch, from the live display size (the system list reports backing pixels, 2x points).
local function legacySide(ctx)
    local list = ctx.data.system and ctx.data.system.displays
    if list then
        for _, d in ipairs(list) do
            if type(d.w) == "number" and type(d.h) == "number" and d.h > 0 and math.abs(d.w / d.h - NATIVE_ASPECT) < 0.01 then
                return d.w / 4 * (1 - NATIVE_NOTCH / NATIVE_W)
            end
        end
    end
    return FALLBACK_SIDE
end

-- Legacy: the system list carries no names, so the external is the first entry that is not the built-in panel's aspect ratio.
local function legacyExternal(ctx)
    local list = ctx.data.system and ctx.data.system.displays
    for _, d in ipairs(list or {}) do
        if type(d.w) == "number" and type(d.h) == "number" and d.h > 0 and math.abs(d.w / d.h - NATIVE_ASPECT) >= 0.01 then
            return d.w
        end
    end
    return nil
end

local cache = { raw = nil, map = nil }
local function decode(raw)
    if cache.raw ~= raw then
        local ok, map = pcall(json.decode, raw)
        cache.raw = raw
        cache.map = if ok and type(map) == "table" then map else nil
    end
    return cache.map
end

local function forBar(ctx)
    local bar = ctx.data.bar
    local raw = ctx.data.vars and ctx.data.vars.display_geometry
    if type(raw) == "string" and raw ~= "" then
        local map = decode(raw)
        local entry = if map then (map[bar.monitorId] or map[bar.monitor]) else nil
        if type(entry) == "table" and type(entry.w) == "number" then
            if type(entry.ns) == "number" and type(entry.ne) == "number" then
                return { notch = true, width = entry.w, left = entry.ns, right = entry.w - entry.ne }
            end
            return { notch = false, width = entry.w }
        end
    end
    if bar.monitor == BUILT_IN then
        local side = legacySide(ctx)
        return { notch = true, width = nil, left = side, right = side }
    end
    return { notch = false, width = legacyExternal(ctx) }
end

return table.freeze({ forBar = forBar })
