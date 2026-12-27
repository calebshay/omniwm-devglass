-- Devglass clock: the stock clock with strftime-style formats for the date and time (rendered separately,
-- the date in the secondary colour). An empty time format follows the system clock (12/24h, locale).
-- Formats go through os.date (C89 specifiers plus the expansions below);
-- a bad format falls back to the default. Seconds do tick (the bar re-renders more often than once a minute).

-- Re-render every second so a %S in the time format ticks on its own, not only when other widgets redraw the bar.
interval = 1

local look = require("../lib/look")
local calendar = require("../lib/calendar")

local DEFAULT_DATE = "%a, %b %-d"

-- Luau's os.date only knows the C89 specifiers, so the common C99/GNU ones are expanded here first:
-- %e %k %l (space-padded day / 24h hour / 12h hour), %P (am/pm), %F %T %D %R, and the "%-x" no-padding flag.
local COMPOSITE = { F = "%Y-%m-%d", T = "%H:%M:%S", D = "%m/%d/%y", R = "%H:%M" }
local SPACE_PADDED = { e = "d", k = "H", l = "I" }

local function expand(template: string): string
    local out, i = {}, 1
    while i <= #template do
        local ch = string.sub(template, i, i)
        local spec = string.sub(template, i + 1, i + 1)
        if ch ~= "%" or spec == "" then
            out[#out + 1] = ch
            i += 1
        elseif spec == "-" and string.match(string.sub(template, i + 2, i + 2), "%a") then
            local ok, value = pcall(os.date, "%" .. string.sub(template, i + 2, i + 2))
            if ok then
                local trimmed = (string.gsub(value, "^[0 ]+(.)", "%1"))
                out[#out + 1] = (string.gsub(trimmed, "%%", "%%%%"))
            else
                out[#out + 1] = "%-"
            end
            i += 3
        else
            if COMPOSITE[spec] then
                out[#out + 1] = COMPOSITE[spec]
            elseif SPACE_PADDED[spec] then
                local padded = (string.gsub(os.date("%" .. SPACE_PADDED[spec]), "^0", " "))
                out[#out + 1] = (string.gsub(padded, "%%", "%%%%"))
            elseif spec == "P" then
                out[#out + 1] = string.lower(os.date("%p"))
            else
                out[#out + 1] = "%" .. spec
            end
            i += 2
        end
    end
    return table.concat(out)
end

local function format(template: any, fallback: string?): string?
    if type(template) ~= "string" or template == "" then
        return fallback
    end
    local ok, text = pcall(function() return os.date(expand(template)) end)
    if ok and type(text) == "string" and text ~= "" then
        return text
    end
    return fallback
end

local function parts(ctx)
    local data = ctx.data
    local hour, minute, meridiem = string.match(string.gsub(data.clock, "\u{202F}", " "), "^(%d+)[:.](%d%d)%s*(%a*)$")
    if not hour then
        hour, minute, meridiem = os.date("%H"), os.date("%M"), ""
    end
    local timeFormat = ctx.select("settings", "timeFormat")
    local custom = type(timeFormat) == "string" and timeFormat ~= ""
    return {
        time = format(timeFormat, data.clock),
        customTime = custom,
        date = format(ctx.select("settings", "dateFormat"), nil) or format(DEFAULT_DATE, data.date) or data.date,
        hour = string.format("%02d", tonumber(hour)), minute = minute,
        meridiem = if meridiem ~= "" then string.lower(meridiem) else nil,
        showDate = ctx.select("settings", "date") ~= false, showIcon = ctx.select("settings", "icon") == true,
    }
end

function render(ctx)
    local m = parts(ctx)
    local click = look.clockClick
    local behaviour = { onClick = click or ui.popout, onRightClick = if click then ui.popout else nil }
    local button = look.clockBar and look.clockBar(ctx, m)
    if not button then
        local scale = look.scale(ctx)
        local props = table.clone(behaviour)
        if ctx.select("bar", "style", "vertical") then
            props.gap = 0
            props.pad = 2 * scale
            if m.showIcon then
                props[#props + 1] = look.glyph{ name = "calendar", size = 12 * scale }
            end
            props[#props + 1] = look.text{ text = m.hour, size = 11 * scale, weight = "medium" }
            props[#props + 1] = look.text{ text = m.minute, size = 11 * scale }
            if m.meridiem then
                props[#props + 1] = look.text{ text = m.meridiem, size = 9 * scale, color = "secondaryForeground" }
            end
        else
            props.gap = 8 * scale
            if m.showIcon then
                props[#props + 1] = look.barGlyph(ctx, { name = "calendar" })
            end
            if m.showDate then
                props[#props + 1] = look.text{ text = m.date, size = 13 * scale, color = "secondaryForeground" }
            end
            props[#props + 1] = look.text{ text = m.time, size = 13 * scale, weight = "medium",
                reserve = if m.customTime then nil else "00:00 PM" }
            if m.customTime then
                -- the stock reserve doubles as right padding inside the pill; keep that room for custom formats
                props[#props + 1] = ui.box{ w = 6 * scale, h = 1 }
            end
        end
        button = look.bar(ctx, props)
    end
    for key, value in behaviour do
        button[key] = value
    end
    return button
end

-- Specifiers shown in the reference: { specifier, description }. The example column is rendered live.
local REFERENCE = {
    { "%a", "weekday, short" }, { "%A", "weekday, full" },
    { "%b", "month name, short" }, { "%B", "month name, full" },
    { "%m", "month number, 01-12" }, { "%d", "day of month, 01-31" },
    { "%-d", "day of month, no zero pad" }, { "%e", "day of month, space pad" },
    { "%y", "year, 2 digits" }, { "%Y", "year, 4 digits" }, { "%j", "day of year, 001-366" },
    { "%H", "hour, 24-hour, 00-23" }, { "%k", "hour, 24-hour, space pad" },
    { "%I", "hour, 12-hour, 01-12" }, { "%l", "hour, 12-hour, space pad" },
    { "%M", "minute, 00-59" }, { "%S", "second, 00-59" },
    { "%p", "AM / PM" }, { "%P", "am / pm" }, { "%Z", "time zone" },
    { "%F", "date as year-month-day" }, { "%T", "time as hour:minute:second" },
    { "%D", "date as month/day/year" }, { "%R", "time as hour:minute (24-hour)" },
}

-- With "Show format reference" on, the popout shows this cheat sheet instead of the calendar (stacking both made
-- the popout taller than small screens); turn the option off again to get the calendar back.
function popout(ctx)
    if ctx.select("settings", "formatHelp") ~= true then
        return calendar.popout(ctx)
    end
    local width = look.panelWidth("clock")
    local codeW, nowW, gap = 32, 84, 6
    local meaningW = width - codeW - nowW - gap * 2
    local rows = { w = width, gap = 3 }
    rows[1] = ui.row{ w = width, gap = gap,
        look.text{ text = "Code", size = 11, color = "secondaryForeground", w = codeW },
        look.text{ text = "Meaning", size = 11, color = "secondaryForeground", w = meaningW },
        look.text{ text = "Now", size = 11, color = "secondaryForeground", w = nowW } }
    for _, entry in ipairs(REFERENCE) do
        rows[#rows + 1] = ui.row{ w = width, gap = gap,
            look.text{ text = entry[1], size = 12, weight = "medium", color = "accent", w = codeW },
            look.text{ text = entry[2], size = 12, w = meaningW },
            look.text{ text = format(entry[1], "") or "", size = 12, color = "secondaryForeground", w = nowW } }
    end
    rows[#rows + 1] = look.text{ text = "%-m, %-d, %-I drop the zero padding.", size = 11,
        color = "secondaryForeground", w = width }
    rows[#rows + 1] = look.text{ text = "%% prints a literal %.", size = 11, color = "secondaryForeground", w = width }
    local props = { w = width + 28, look.heading and look.heading("Date/time formats (strftime)")
        or look.text{ text = "Date/time formats (strftime)", size = 13, weight = "medium" }, ui.column(rows) }
    return look.panel(ctx, props)
end
