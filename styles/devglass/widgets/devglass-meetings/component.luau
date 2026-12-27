-- Meetings for the island, from OmniWM's native calendar data (every calendar in Calendar.app, all-day events skipped).
-- compact: countdown / start time of the next event; peek: opens `leadMinutes` before it starts (once per event);
-- expanded: the upcoming agenda (click a row to open it in Calendar). devglass-island re-renders every second, so the
-- countdown and the peek timing tick on their own.
local notice = require("../lib/lake/services/notice")
local view = require("../lib/lake/view")

local BLUE, AMBER, ORANGE, RED = "#60a5fa", "#fbbf24", "#fb923c", "#f87171"
local PILL_AFTER_START = 300 -- the pill stays (red, "Now") this long after the start, for latecomers

local function clockText(ctx, seconds)
    local ok, text = pcall(function() return ctx.format.date(seconds, "jmm") end)
    return if ok and type(text) == "string" and text ~= "" then text else os.date("%H:%M", seconds)
end

local function dayKey(seconds)
    local t = os.date("*t", seconds)
    return t.year * 400 + t.yday
end

local function dayLabel(ctx, seconds)
    local today = dayKey(ctx.data.seconds)
    local key = dayKey(seconds)
    if key == today then return nil end
    if key == dayKey(ctx.data.seconds + 86400) then return "Tomorrow" end
    return os.date("%a", seconds)
end

-- Timed events that have not ended yet, earliest start first.
local function upcoming(ctx)
    local data = ctx.data.calendar
    local list = {}
    if data and data.access == "full" then
        for _, event in data.events do
            if not event.allDay and event["end"] > ctx.data.seconds then list[#list + 1] = event end
        end
        table.sort(list, function(a, b) return a.start < b.start end)
    end
    return list
end

local function minutesAway(ctx, event)
    return math.ceil((event.start - ctx.data.seconds) / 60)
end

-- "Now", "12m", "10:30", "Tue 9:00": short enough for a compact wing.
local function when(ctx, event)
    local minutes = minutesAway(ctx, event)
    if minutes <= 0 then return "Now" end
    if minutes < 60 then return string.format("%dm", minutes) end
    local label = dayLabel(ctx, event.start)
    local time = clockText(ctx, event.start)
    if label == "Tomorrow" then label = "Tmrw" end
    return if label then label .. " " .. time else time
end

local function eventColor(event)
    return if type(event.color) == "string" and string.sub(event.color, 1, 1) == "#" then event.color else BLUE
end

-- Urgency color of the pill as the start gets closer: blue (10m) -> amber (5m) -> orange (2m) -> red (now).
local function urgency(ctx, event)
    local minutes = minutesAway(ctx, event)
    if minutes <= 0 then return RED end
    if minutes <= 2 then return ORANGE end
    if minutes <= 5 then return AMBER end
    return BLUE
end

local function pillWindow(ctx, event, options)
    local away = event.start - ctx.data.seconds
    return away <= (options.pillMinutes or 10) * 60 and away > -PILL_AFTER_START
end

local function permission(ctx, data)
    if not data then return nil end
    if data.access == "notDetermined" then return "Allow Calendar Access", "calendar authorize" end
    if data.access ~= "full" then return "Open Calendar Privacy Settings", "calendar settings" end
    return nil
end

local function openEvent(event)
    return function() omniwm.run("calendar open " .. event.id) end
end

local function compact(ctx)
    local data = ctx.data.calendar
    if not data then return view.compact(ctx, "calendar", "Calendar", view.secondary) end
    if data.access ~= "full" then return view.compact(ctx, "calendar.badge.exclamationmark", "No access", view.secondary) end
    local event = upcoming(ctx)[1]
    -- Compact only cares about today; tomorrow's events live in the expanded agenda.
    if not event or dayKey(event.start) ~= dayKey(ctx.data.seconds) then return view.compact(ctx, "calendar", "Clear", view.secondary) end
    local props = ctx.view.props or {}
    if props.secondary then
        -- The side pill: icon and countdown in the urgency color.
        local color = urgency(ctx, event)
        return ui.stack{ w = 80, h = 20,
            ui.row{ gap = 5, ui.symbol{ name = "calendar", size = 14, color = color },
                ui.text{ text = when(ctx, event), size = 12, weight = "bold", color = color } } }
    end
    return view.compact(ctx, "calendar", when(ctx, event), if minutesAway(ctx, event) <= 15 then urgency(ctx, event) else view.foreground)
end

local function subtitle(event)
    local text = event.time or ""
    local location = event.location
    if type(location) == "string" and location ~= "" and string.sub(location, 1, 4) ~= "http" then
        text = if text ~= "" then text .. " · " .. location else location
    end
    return text
end

local function peek(ctx)
    local event = upcoming(ctx)[1]
    if not event then return compact(ctx) end
    local width = math.max(1, math.min(ctx.view.w or 380, 380) - 28)
    local top = (ctx.view.props or {}).top or 32
    local minutes = minutesAway(ctx, event)
    local words
    if minutes <= 0 then words = "Starting now"
    elseif minutes < 60 then words = string.format("In %d min", minutes)
    elseif dayKey(event.start) == dayKey(ctx.data.seconds) then words = string.format("In %dh %dm", minutes // 60, minutes % 60)
    else words = dayLabel(ctx, event.start) or "Today" end
    return ui.stack{ align = "top", view.compact(ctx, "calendar", words, urgency(ctx, event)),
        ui.column{ key = "meeting-peek", gap = 3, w = width, align = "top", dy = top, center = false,
            ui.text{ text = event.title, size = 12, weight = "semibold", color = view.foreground, maxWidth = width },
            ui.text{ text = (if dayLabel(ctx, event.start) then dayLabel(ctx, event.start) .. " " else "") .. subtitle(event), size = 11, color = view.secondary, maxWidth = width } } }
end

local function expanded(ctx)
    local data = ctx.data.calendar
    local width = math.max(1, math.min(ctx.view.w or 520, 520) - 48)
    local props = ctx.view.props or {}
    local rows = { gap = 10, align = "top", dy = props.top or 0, center = false }
    local text, command = permission(ctx, data)
    if text then
        rows[#rows + 1] = ui.row{ gap = 8, pad = 6, radius = 10, hover = "#ffffff18", onClick = function() omniwm.run(command) end,
            ui.symbol{ name = "lock.fill", size = 14, color = view.secondary },
            ui.text{ text = text, size = 12, color = view.foreground } }
        return ui.column(rows)
    end
    local list = upcoming(ctx)
    local today = 0
    for _, event in list do if dayKey(event.start) == dayKey(ctx.data.seconds) then today += 1 end end
    rows[#rows + 1] = ui.text{ size = 13, weight = "semibold", color = view.foreground,
        text = if #list == 0 then "Nothing coming up" elseif today > 0 then string.format("%d left today · %d upcoming", today, #list)
            else string.format("Nothing more today · %d upcoming", #list) }
    -- Only as many rows as fit below the notch: row ~39 (two text lines + padding) + 10 gap; ~26 for the summary and its gap.
    local available = (ctx.view.h or 300) - (props.top or 0) - 12
    local limit = math.clamp(math.floor((available - 26) / 49), 1, 8)
    for index, event in list do
        if index > limit then break end
        local label = dayLabel(ctx, event.start)
        local right = if label then label .. " " .. clockText(ctx, event.start) else when(ctx, event)
        rows[#rows + 1] = ui.row{ key = "m" .. event.id, gap = 10, w = width, pad = 4, radius = 10, hover = "#ffffff18",
            onClick = openEvent(event), help = "Open in Calendar",
            ui.box{ w = 4, h = 28, radius = 2, fill = eventColor(event) },
            ui.column{ gap = 2, center = false, grow = 1,
                ui.text{ text = event.title, size = 12, color = view.foreground, maxWidth = width - 110 },
                ui.text{ text = subtitle(event), size = 11, color = view.secondary, maxWidth = width - 110 } },
            ui.text{ text = right, size = 11, weight = "medium", color = if minutesAway(ctx, event) <= 15 then urgency(ctx, event) else view.secondary } }
    end
    return ui.column(rows)
end

local function activity(ctx)
    local options = ctx.instance.options
    local state = ctx.instance.state
    local event = upcoming(ctx)[1]
    local pin = 0
    if event then
        -- Urgency rank for the side pill (policy.placed): the closer the start, the harder it is to outbid.
        local minutes = minutesAway(ctx, event)
        pin = if not pillWindow(ctx, event, options) then 0 elseif minutes <= 0 then 40 elseif minutes <= 2 then 30
            elseif minutes <= 5 then 20 else 10
        -- One peek per event, when it enters the lead window.
        local away = event.start - ctx.data.seconds
        if away > 0 and away <= (options.leadMinutes or 5) * 60 and state.notifiedId ~= event.id then
            state.notifiedId = event.id
            notice.emit(ctx.instance, "meeting")
        end
    end
    -- pinSide: from `pillMinutes` before the start the island keeps this component in the side pill (see policy.placed).
    return { priority = options.idlePriority or 3, label = if event then event.title else nil, alert = state.notice, pinSide = if pin > 0 then pin else nil }
end

return { views = { compact = compact, peek = peek, expanded = expanded }, activity = activity }
