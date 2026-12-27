-- Audio visualizer layer for devglass-lpill: glass columns bound to the system audio spectrum (updated natively at 30 Hz, no Luau
-- re-render), drawn inside devglass-lpill's stack so nothing shows until audio plays. Needs System Audio Recording permission.
--
-- The right end comes from devglass-lpill's own geometry (the notch position), so it lands the same distance inside the pill in every
-- window state. bar.workspacesRoom is no use for that: it is global to the bar and moves with the trailing lane's contents.
-- Only the left start is estimated: where the free space begins = fixed left chrome (Apple/app menu buttons, gaps) + the
-- workspaces strip + the scratchpads. The strip estimate mirrors default/widgets/workspaces (pills indicator, labels on); the
-- scratchpad width mirrors lib/look.luau (1 pt label, one slot per app, 7 pt between pills). Columns ease down at both ends, so
-- an estimate that is a little off hides the first columns behind the icons instead of leaving a visible edge.
local LEFT_CHROME = 133 -- points from the pill's left edge to the strip start, calibrated on a 13" MacBook Air (Apple + app menu + gaps)
local PAD = 8
local MIN_WIDTH = 40
local MAX_COLS = 64 -- ui.glass allows at most 64 shapes
local EDGE_COLS = 5 -- columns eased down at each end
local END_GAP = 2 -- the last column stops this far inside the pill's end
local MAX_SCRATCHPAD_ICONS = 4
local COLORS = { accent = "accent/0.75", foreground = "foreground/0.8", green = "#4ADE80C0", orange = "#FB923CC0",
    purple = "#C084FCC0", pink = "#F472B6C0", red = "#F87171C0" }

local function stripWidth(ctx)
    local bar = ctx.data.bar
    local style = bar.style
    local scale = style.height / 32
    local slot, icon, text = 22 * scale, 18 * scale, 13 * scale
    local edge, gap, pillGap = 6, 2, 6
    local total, pills = 0, 0
    for _, ws in ipairs(bar.workspaces) do
        if bar.island == "all" or ws.focused == (bar.island == "active") then
            local tiled, floating = 0, 0
            for _, item in ipairs(ws.windows) do
                if item.floating then floating += 1 else tiled += 1 end
            end
            local sizes = { edge }
            local hasIcons = tiled + floating > 0
            if style.labels or not hasIcons then
                local len = utf8.len(ws.name) or #ws.name
                local mark
                if len <= 2 then
                    mark = (len == 1 and 16 or 28) * scale
                else
                    mark = (ctx.format.measure(ws.name, { size = text, weight = ws.focused and "semibold" or "medium" }))
                end
                sizes[#sizes + 1] = mark
                if hasIcons then sizes[#sizes + 1] = 5 end
            end
            for _ = 1, tiled do sizes[#sizes + 1] = slot end
            if floating > 0 then
                if tiled > 0 then sizes[#sizes + 1] = 5 end
                local symbol = math.max(10, icon * 0.58)
                sizes[#sizes + 1] = 4 + symbol + floating * slot + (floating + 2) * 3
            end
            sizes[#sizes + 1] = edge
            local len = math.max(0, #sizes - 1) * gap
            for _, s in ipairs(sizes) do len += s end
            total += len
            pills += 1
        end
    end
    return total + math.max(0, pills - 1) * pillGap
end

local function scratchpadsWidth(ctx)
    local bar = ctx.data.bar
    if bar.island == "active" then
        return 0
    end
    local slot = 22 * (bar.style.height / 32)
    local total, count = 0, 0
    for _, scratchpad in ipairs(bar.scratchpads or {}) do
        total += 1 + math.min(#scratchpad.windows, MAX_SCRATCHPAD_ICONS) * slot
        count += 1
    end
    return total + math.max(0, count - 1) * 7
end

local M = {}


-- Returns the glass layers (the columns, plus the falling trail behind them when enabled) for devglass-lpill to draw, or nil when disabled, on a display without a notch, or when there is no
-- room. `pillWidth` is devglass-lpill's width.
function M.layer(ctx: Context, pillWidth: number, height: number)
    local settings = ctx.data.settings or {}
    if settings.visualizer ~= true then
        return nil
    end
    -- Low Power Mode: stay off, so the pill is just glass and nothing asks for the audio spectrum.
    local power = ctx.data.power
    if power ~= nil and power.lowPower == true then
        return nil
    end
    local colW = math.floor(math.max(2, math.min(10, tonumber(settings.vizColumnWidth) or 4)))
    local colGap = math.max(2, math.floor(colW * 0.75 + 0.5))
    local gain = math.max(0.5, math.min(10, tonumber(settings.vizGain) or 3))
    local order = settings.vizOrder or "low_to_high"
    local bars = settings.vizLook == "bars"
    local color = settings.vizColor or "accent"
    local chrome = math.max(0, math.min(400, tonumber(settings.vizLeftOffset) or LEFT_CHROME))
    local start = chrome + stripWidth(ctx) + scratchpadsWidth(ctx) -- from lpill's left edge
    local vw = math.floor(pillWidth - END_GAP - start)
    if vw < MIN_WIDTH then
        return nil
    end
    local inner = height - 8
    local count = math.min(MAX_COLS, math.floor((vw - 2 * PAD + colGap) / (colW + colGap)))
    local fade = math.max(1, math.min(EDGE_COLS, math.floor(count / 4)))

    -- One column. `slow` binds it to the same band with a slow spring (the falling trail); `first`/`last` select a slice.
    local function column(i: number, key: string, slow: boolean, dx: number)
        local t = (i - 1) / math.max(1, count - 1)
        local band = if order == "high_to_low" then 1 - t
            elseif order == "bass_in_middle" then math.abs(2 * t - 1)
            elseif order == "bass_at_edges" then 1 - math.abs(2 * t - 1)
            else t
        -- Ease the first and last columns down to nothing: tall flat ends catch a hard white rim highlight.
        local edge = math.min(i, count + 1 - i) / (fade + 1)
        local taper = if edge >= 1 then 1 else edge * edge * (3 - 2 * edge)
        local binding = { band = band, gain = gain, taper = taper, inset = 1, threshold = 1 }
        if slow then
            binding.response = 1.1
            binding.bounce = 0
        end
        return ui.shape{ key = key .. i, w = colW, h = inner, dx = dx, dy = 4, align = "topLeading", radius = colW / 2,
            hit = false, spectrum = binding }
    end
    local function glass(key: string, fill: string, columns, groupDx: number, groupW: number, blurRadius: number)
        return ui.glass{ key = key, blend = if bars then 0 else 10, blurRadius = blurRadius, saturation = 1.6, fill = fill,
            shadowRadius = 0, align = "leading", dx = start + groupDx, w = groupW, h = height, table.unpack(columns) }
    end

    local layers = {}
    if settings.vizTrail == true then
        local trail = {}
        for i = 1, count do
            trail[#trail + 1] = column(i, "viztrail", true, PAD + (i - 1) * (colW + colGap))
        end
        layers[#layers + 1] = glass("viz-trail", "foreground/0.28", trail, 0, vw, 4)
    end
    local columns = {}
    for i = 1, count do
        columns[#columns + 1] = column(i, "viz", false, PAD + (i - 1) * (colW + colGap))
    end
    layers[#layers + 1] = glass("viz-cols", COLORS[color] or COLORS.accent, columns, 0, vw, 4)
    return layers
end

M.stripWidth = stripWidth
M.scratchpadsWidth = scratchpadsWidth
return table.freeze(M)
