-- A single timer for the island. The design (setter, presets, ring and countdown) follows the timer in Atoll
-- (https://github.com/Ebullioscopic/Atoll); this is an independent implementation, no Atoll code is used.
-- Wings and peek only show the countdown (and the name); every control lives in the expanded view, because a click on the wings or the peek expands the island anyway.
-- State is kept in omniwm.store so a running or paused timer survives a restart:
--   { name?, color, total, endAt? (epoch, running), paused? (seconds left, paused), done?, ack? }
local notice = require("../lib/lake/services/notice")
local view = require("../lib/lake/view")

local STORE_KEY = "timer"
local DEFAULT_COLOR = "#4ade80"
local DONE_COLOR = "#f87171"
local STALE_AFTER = 30 -- a timer that ended longer ago than this (OmniWM was closed) is marked done without a new alert
local RING = "M12 2.5 A9.5 9.5 0 1 1 12 21.5 A9.5 9.5 0 1 1 12 2.5"

-- ---- state -----------------------------------------------------------------------------------------------------------

local function load(ctx)
    local state = ctx.instance.state
    if not state.loaded then
        state.loaded = true
        local stored = omniwm.store.get(STORE_KEY)
        state.timer = if type(stored) == "table" and stored.total then stored else nil
    end
    return state.timer
end

local function save(ctx, timer)
    ctx.instance.state.timer = timer
    local ok, err = omniwm.store.set(STORE_KEY, timer or {})
    if not ok and err then omniwm.log("timer: could not persist:", err) end
end

local function remaining(ctx, timer)
    if timer.endAt then return math.max(0, timer.endAt - ctx.data.seconds) end
    return timer.paused or timer.total
end

-- "idle" | "running" | "paused" | "done"
local function phase(ctx, timer)
    if not timer then return "idle" end
    if timer.done then return "done" end
    if timer.endAt then return if remaining(ctx, timer) <= 0 then "done" else "running" end
    if timer.paused then return "paused" end
    return "idle"
end

local function start(ctx, name, color, total)
    if total <= 0 then return end
    save(ctx, { name = name, color = color or DEFAULT_COLOR, total = total, endAt = ctx.data.seconds + total })
end

local function pause(ctx, timer)
    save(ctx, { name = timer.name, color = timer.color, total = timer.total, paused = remaining(ctx, timer) })
end

local function resume(ctx, timer)
    save(ctx, { name = timer.name, color = timer.color, total = timer.total, endAt = ctx.data.seconds + (timer.paused or timer.total) })
end

-- Sound: provider.py plays a macOS system sound. Without approval (or with "None") the timer is visual only.
local function chime(ctx)
    local options = ctx.instance.options
    local sound = options.sound or "Glass"
    if sound == "None" then return end
    local _, err = omniwm.provider.send("play", { sound = sound, count = options.repeats or 2 })
    if err then omniwm.log("timer: no alarm sound:", err) end
end

local function hush()
    omniwm.provider.send("stop", {})
end

local function clear(ctx)
    hush()
    save(ctx, nil)
end

-- ---- formatting ------------------------------------------------------------------------------------------------------

local function clock(seconds)
    seconds = math.max(0, math.ceil(seconds))
    local h, m, s = seconds // 3600, (seconds % 3600) // 60, seconds % 60
    if h > 0 then return string.format("%d:%02d:%02d", h, m, s) end
    return string.format("%d:%02d", m, s)
end

local function presets(ctx)
    local options = ctx.instance.options
    local list = {}
    for index = 1, 3 do
        list[#list + 1] = {
            name = options["preset" .. index .. "Name"] or "Timer",
            seconds = math.floor((options["preset" .. index .. "Minutes"] or 5) * 60),
            color = options["preset" .. index .. "Color"] or DEFAULT_COLOR,
        }
    end
    return list
end

local function ring(fraction, size, color)
    fraction = math.clamp(fraction, 0, 1)
    local children = { w = size, h = size,
        ui.path{ w = size, h = size, viewBox = { 0, 0, 24, 24 }, d = RING, border = "#ffffff2a", borderWidth = 2.6 } }
    if fraction > 0.004 then
        local d = RING
        if fraction < 0.999 then
            local angle = fraction * 2 * math.pi
            d = string.format("M12 2.5 A9.5 9.5 0 %d 1 %.2f %.2f", if angle > math.pi then 1 else 0,
                12 + 9.5 * math.sin(angle), 12 - 9.5 * math.cos(angle))
        end
        children[#children + 1] = ui.path{ w = size, h = size, viewBox = { 0, 0, 24, 24 }, d = d, border = color, borderWidth = 2.6 }
    end
    return ui.stack(children)
end

-- ---- compact and peek ------------------------------------------------------------------------------------------------

local function compact(ctx)
    local props = ctx.view.props or {}
    if props.hidden then return ui.box{ w = 0, h = 0 } end
    local timer = load(ctx)
    local current = phase(ctx, timer)
    if current == "idle" then return view.compact(ctx, "timer", "Timer", view.secondary) end
    local wing = if props.secondary then 36 else 70
    local gap = props.notchGap or 0
    local slack = math.max(0, (ctx.view.w or 0) - (wing * 2 + gap)) / 2
    local color, text, fraction
    if current == "done" then
        color, text, fraction = DONE_COLOR, "Done", 1
    else
        local left = remaining(ctx, timer)
        color = timer.color or DEFAULT_COLOR
        text, fraction = clock(left), left / timer.total
        if current == "paused" then color = view.secondary end
    end
    return ui.row{ gap = 0,
        ui.box{ w = math.max(0.1, slack), h = 1 },
        ui.stack{ w = wing, h = 20, ring(fraction, 19, color) },
        ui.box{ w = gap, h = 1 },
        ui.stack{ w = wing, h = 20, ui.text{ text = text, size = 12, weight = "bold", style = "mono", color = if current == "paused" then view.secondary else view.foreground, maxWidth = wing - 6 } },
        ui.box{ w = math.max(0.1, slack), h = 1 } }
end

local function clockText(ctx, seconds)
    local ok, text = pcall(function() return ctx.format.date(seconds, "jmm") end)
    return if ok and type(text) == "string" and text ~= "" then text else os.date("%H:%M", seconds)
end

local function peek(ctx)
    local timer = load(ctx)
    local current = phase(ctx, timer)
    local width = math.max(1, math.min(ctx.view.w or 380, 380) - 40)
    local top = ((ctx.view.props or {}).top or 32) + 4
    if current == "idle" then
        return ui.stack{ align = "top", compact(ctx),
            ui.column{ key = "timer-peek", w = width, align = "top", dy = top, center = false,
                ui.text{ text = "No timer running", size = 12, color = view.secondary } } }
    end
    local name = timer.name or "Timer"
    local color = if current == "done" then DONE_COLOR elseif current == "paused" then view.secondary else timer.color or DEFAULT_COLOR
    local left = if current == "done" then 0 else remaining(ctx, timer)
    local detail
    if current == "running" then detail = "ends " .. clockText(ctx, timer.endAt)
    elseif current == "paused" then detail = "paused"
    else detail = "finished" end
    return ui.stack{ align = "top", compact(ctx),
        ui.column{ key = "timer-peek", gap = 7, w = width, align = "top", dy = top, center = false,
            ui.row{ w = width, gap = 8,
                ui.text{ text = if current == "done" then name .. " done" else name, size = 13, weight = "bold", color = color, maxWidth = width - 110 },
                ui.box{ grow = 1 },
                ui.text{ text = detail, size = 12, color = view.secondary } },
            ui.progress{ value = if current == "done" then 1 else left / timer.total, w = width, h = 4, color = color } } }
end

-- ---- expanded --------------------------------------------------------------------------------------------------------

local function textButton(symbol, label, fill, action, w, h)
    return ui.row{ gap = 6, pad = 10, w = w, h = h, radius = 14, fill = fill, hover = "#ffffff22", pressScale = 0.97, onClick = action,
        ui.box{ grow = 1 },
        ui.symbol{ name = symbol, size = 15, color = view.foreground },
        ui.text{ text = label, size = 14, weight = "semibold", color = view.foreground },
        ui.box{ grow = 1 } }
end

local LIMITS = { h = 23, m = 59, s = 59 }

-- Everything in the expanded view is sized from the room the island gives it: dim = { avail, leftW, rightW }.
local function unit(ctx, dim, key, label)
    local state = ctx.instance.state
    local function step(delta)
        return function() state[key] = ((state[key] or 0) + delta) % (LIMITS[key] + 1) end
    end
    local function chevron(symbol, delta)
        return ui.stack{ w = dim.unitW, h = dim.chevronH, radius = 8, hover = "#ffffff22", pressScale = 0.94, onClick = step(delta),
            ui.symbol{ name = symbol, size = 13, color = view.secondary } }
    end
    return ui.column{ gap = 3, center = true,
        chevron("chevron.up", 1),
        ui.stack{ w = dim.unitW, h = dim.digitH, radius = 14, fill = "#ffffff12",
            ui.text{ text = string.format("%02d", state[key] or 0), size = math.floor(dim.digitH * 0.6), weight = "bold", style = "mono", color = view.foreground } },
        chevron("chevron.down", -1),
        ui.text{ text = label, size = 11, color = view.secondary } }
end

local function setter(ctx, dim)
    local state = ctx.instance.state
    if state.h == nil then state.h, state.m, state.s = 0, 10, 0 end
    local colon = ui.text{ text = ":", size = 28, weight = "bold", color = view.secondary }
    local total = state.h * 3600 + state.m * 60 + state.s
    local buttonW = math.floor((dim.leftW - 8) / 2)
    return ui.column{ gap = 12, center = true,
        ui.row{ gap = 6, unit(ctx, dim, "h", "Hours"), colon, unit(ctx, dim, "m", "Minutes"), colon, unit(ctx, dim, "s", "Seconds") },
        ui.row{ gap = 8,
            textButton("play.fill", "Start", if total > 0 then "#3f9a4d" else "#ffffff14", function() start(ctx, nil, DEFAULT_COLOR, total) end, buttonW, dim.buttonH),
            textButton("arrow.counterclockwise", "Reset", "#ffffff18", function() state.h, state.m, state.s = 0, 10, 0 end, buttonW, dim.buttonH) } }
end

local function running(ctx, dim, timer, current)
    local left = remaining(ctx, timer)
    local color = if current == "done" then DONE_COLOR else timer.color or DEFAULT_COLOR
    local name = timer.name or "Timer"
    local size = dim.ringSize
    local centre = ui.text{ text = if current == "done" then "Done" else clock(left), size = math.floor(size * 0.24), weight = "bold", style = "mono", color = view.foreground }
    local buttonW = math.floor((dim.leftW - 8) / 2)
    local buttons
    if current == "done" then
        buttons = ui.row{ gap = 8,
            textButton("arrow.clockwise", "Restart", "#3f9a4d", function() start(ctx, timer.name, timer.color, timer.total) end, buttonW, dim.buttonH),
            textButton("checkmark", "Dismiss", "#ffffff18", function() clear(ctx) end, buttonW, dim.buttonH) }
    else
        buttons = ui.row{ gap = 8,
            textButton(if current == "paused" then "play.fill" else "pause.fill", if current == "paused" then "Resume" else "Pause", "#ffffff18",
                function() if current == "paused" then resume(ctx, timer) else pause(ctx, timer) end end, buttonW, dim.buttonH),
            textButton("xmark", "Cancel", "#7f1d1d", function() clear(ctx) end, buttonW, dim.buttonH) }
    end
    return ui.column{ gap = 10, center = true,
        ui.text{ text = if current == "done" then name .. " done" else name, size = 14, weight = "semibold", color = color },
        ui.stack{ w = size, h = size, ring(if current == "done" then 1 else left / timer.total, size, color), centre },
        buttons }
end

local function presetRow(ctx, dim, preset)
    local dot = math.floor(dim.presetH * 0.52)
    return ui.row{ key = "preset-" .. preset.name, gap = 12, w = dim.rightW, h = dim.presetH, pad = 12, radius = 16, fill = "#ffffff0d", hover = "#ffffff1c",
        pressScale = 0.98, onClick = function() start(ctx, preset.name, preset.color, preset.seconds) end,
        help = "Start " .. preset.name,
        ui.box{ w = dot, h = dot, radius = dot / 2, fill = preset.color },
        ui.column{ gap = 2, center = false, grow = 1,
            ui.text{ text = preset.name, size = 15, weight = "bold", color = preset.color, maxWidth = dim.rightW - dot - 70 },
            ui.text{ text = clock(preset.seconds), size = 12, style = "mono", color = view.secondary } },
        ui.symbol{ name = "play.fill", size = 15, color = view.secondary } }
end

local function expanded(ctx)
    local timer = load(ctx)
    local current = phase(ctx, timer)
    -- Opening the island acknowledges a finished timer: the wings stop flagging it (the card below stays until dismissed).
    if current == "done" and not timer.ack then
        timer.ack = true
        timer.done = true
        save(ctx, timer)
        hush()
    end
    local props = ctx.view.props or {}
    local width = math.max(1, math.min(ctx.view.w or 520, 520) - 48)
    local avail = math.max(150, (ctx.view.h or 300) - (props.top or 0) - 14)
    local rightW = math.floor(width * 0.42)
    local leftW = width - rightW - 16 - 12
    local dim = {
        avail = avail, leftW = leftW, rightW = rightW,
        unitW = math.clamp(math.floor((leftW - 48) / 3), 56, 100),
        digitH = math.clamp(math.floor(avail * 0.27), 52, 80),
        chevronH = 24,
        buttonH = math.clamp(math.floor(avail * 0.19), 38, 50),
        presetH = math.clamp(math.floor((avail - 16) / 3), 52, 92),
        ringSize = math.clamp(math.floor(avail * 0.5), 100, 140),
    }
    local list = { gap = 8, center = false, h = avail }
    for _, preset in presets(ctx) do list[#list + 1] = presetRow(ctx, dim, preset) end
    local left = if current == "idle" then setter(ctx, dim) else running(ctx, dim, timer, current)
    return ui.row{ gap = 16, align = "top", dy = props.top or 0, center = false, w = width, h = avail,
        ui.column{ w = leftW + 12, h = avail, center = true, ui.box{ grow = 1 }, left, ui.box{ grow = 1 } },
        ui.column(list) }
end

-- ---- activity --------------------------------------------------------------------------------------------------------

local function activity(ctx)
    local options = ctx.instance.options
    local state = ctx.instance.state
    local timer = load(ctx)
    local current = phase(ctx, timer)
    if current == "done" and not timer.done then
        -- The moment it ends: persist it, and alert once (not for a timer that ended while OmniWM was closed).
        timer.done = true
        local fresh = timer.endAt ~= nil and ctx.data.seconds - timer.endAt < STALE_AFTER
        if not fresh then timer.ack = true end
        save(ctx, timer)
        if fresh then
            notice.emit(ctx.instance, "timer")
            chime(ctx)
        end
    end
    local priority = options.idlePriority or 1
    if current == "running" or current == "paused" then priority = options.runningPriority or 60
    elseif current == "done" and not timer.ack then priority = 90 end
    return { priority = priority, label = if timer then timer.name else nil, alert = state.notice }
end

return { views = { compact = compact, peek = peek, expanded = expanded }, activity = activity }
