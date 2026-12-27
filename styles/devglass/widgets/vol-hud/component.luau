-- Volume / brightness HUD for the island: when either changes, the island peeks open for a moment with a
-- level bar. The first value seen after a reload is only a baseline, so nothing flashes at startup.
-- (macOS's own volume HUD still appears; nothing here can suppress it.)
local notice = require("../lib/lake/services/notice")
local view = require("../lib/lake/view")

local ACCENT = "#e4e4e7"

local function snapshot(ctx)
    -- The helper's live reading wins: OmniWM's own value does not update after the hardware brightness keys.
    local live, liveAt
    local raw = ctx.data.vars.bright_level
    if type(raw) == "string" then
        local decoded = json.decode(raw)
        if type(decoded) == "table" and type(decoded.v) == "number" then
            live = decoded.v
            liveAt = decoded.t
        end
    end
    local brightness = ctx.data.brightness
    -- Epoch seconds of the last brightness *key* press (Karabiner stamps it); nil if never.
    local keyAt = tonumber(ctx.data.vars.bright_key)
    return {
        -- True when the latest change followed a key press, so auto-brightness (ambient light) stays silent.
        keyed = liveAt ~= nil and keyAt ~= nil and liveAt - keyAt >= -1 and liveAt - keyAt <= 3,
        volume = if type(ctx.data.volume) == "number" then ctx.data.volume else nil,
        muted = ctx.data.muted == true,
        brightness = live or (if brightness and brightness.available and type(brightness.value) == "number" then brightness.value else nil),
    }
end

local function volumeIcon(volume, muted)
    if muted or volume == 0 then return "speaker.slash.fill" end
    if volume < 34 then return "speaker.wave.1.fill" end
    if volume < 67 then return "speaker.wave.2.fill" end
    return "speaker.wave.3.fill"
end

-- What the HUD is showing right now: the thing that changed last (falls back to volume).
local function shown(ctx)
    local snap = snapshot(ctx)
    local kind = ctx.instance.state.kind or "volume"
    if kind == "brightness" and snap.brightness then
        return { kind = kind, value = snap.brightness, icon = "sun.max.fill", label = string.format("%d%%", math.floor(snap.brightness + 0.5)) }
    end
    local volume = snap.volume or 0
    return { kind = "volume", value = if snap.muted then 0 else volume, icon = volumeIcon(volume, snap.muted),
        label = if snap.muted then "Muted" else string.format("%d%%", math.floor(volume + 0.5)) }
end

local function bar(value, width)
    return ui.progress{ value = math.clamp(value / 100, 0, 1), w = width, h = 6, radius = 3, color = ACCENT, fill = "#ffffff26" }
end

local function compact(ctx)
    local current = shown(ctx)
    return view.compact(ctx, current.icon, current.label, ACCENT)
end

local function peek(ctx)
    local current = shown(ctx)
    local width = math.max(1, math.min(ctx.view.w or 380, 380) - 28)
    local top = (ctx.view.props or {}).top or 32
    return ui.stack{ align = "top", compact(ctx),
        ui.row{ key = "hud-row", gap = 12, w = width, align = "top", dy = top,
            ui.symbol{ name = current.icon, size = 16, color = ACCENT },
            bar(current.value, math.max(1, width - 40)) } }
end

local function expanded(ctx)
    local snap = snapshot(ctx)
    local width = math.max(1, math.min(ctx.view.w or 520, 520) - 48)
    local rows = { gap = 18, align = "top", dy = (ctx.view.props or {}).top or 0 }
    local volume = snap.volume or 0
    rows[#rows + 1] = ui.row{ gap = 12, w = width,
        ui.symbol{ name = volumeIcon(volume, snap.muted), size = 18, color = ACCENT },
        bar(if snap.muted then 0 else volume, math.max(1, width - 110)),
        ui.text{ text = if snap.muted then "Muted" else string.format("%d%%", math.floor(volume + 0.5)), size = 13,
            weight = "semibold", color = view.foreground } }
    if snap.brightness then
        rows[#rows + 1] = ui.row{ gap = 12, w = width,
            ui.symbol{ name = "sun.max.fill", size = 18, color = ACCENT },
            bar(snap.brightness, math.max(1, width - 110)),
            ui.text{ text = string.format("%d%%", math.floor(snap.brightness + 0.5)), size = 13, weight = "semibold",
                color = view.foreground } }
    end
    return ui.column(rows)
end

local function activity(ctx)
    local snap = snapshot(ctx)
    local state = ctx.instance.state
    local last = state.last
    if last then
        local kind
        if snap.volume ~= last.volume or snap.muted ~= last.muted then
            kind = "volume"
        elseif snap.keyed and snap.brightness ~= nil and last.brightness ~= nil and math.abs(snap.brightness - last.brightness) >= 1 then
            kind = "brightness"
        end
        if kind then
            state.kind = kind
            notice.emit(ctx.instance, kind)
        end
    end
    state.last = snap
    local current = shown(ctx)
    return { priority = ctx.instance.options.priority or 0, label = current.label, alert = state.notice }
end

return { views = { compact = compact, peek = peek, expanded = expanded }, activity = activity }
