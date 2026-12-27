-- Time Machine: bar icon mirroring the macOS menu bar item, and a popout laid out like its menu: status line
-- (latest backup, or progress while one runs), Back Up Now / Stop Backing Up, Browse Time Machine Backups and
-- Open Time Machine Settings. Reads the devglass-timemachine-data widget's shell var (timemachine_status), so it runs no
-- commands itself. Add the devglass-timemachine-data item to a bar lane to feed it.

local look = require("../lib/look")

local STALE_DAYS = 3 -- the icon warns when the newest backup is older than this
local DATA_MAX_AGE = 90 -- seconds; older than this means the provider is not running

local function status(ctx: Context)
    local raw = ctx.data.vars.timemachine_status
    if type(raw) ~= "string" then
        return nil
    end
    local ok, value = pcall(json.decode, raw)
    if not ok or type(value) ~= "table" then
        return nil
    end
    if type(value.ts) == "number" and os.time() - value.ts > DATA_MAX_AGE then
        return nil
    end
    return value
end

local PHASES = {
    Starting = "Preparing backup…", MountingBackupVol = "Connecting to backup disk…", ThinningPreBackup = "Preparing backup…",
    FindingChanges = "Preparing backup…", ThinningPostBackup = "Cleaning up old backups…", Finishing = "Finishing backup…",
    HealthCheckFsck = "Verifying backup disk…", DeletingOldBackups = "Cleaning up old backups…",
}

local function bytes(n: number): string
    local units = { "bytes", "KB", "MB", "GB", "TB" }
    local value, i = n, 1
    while value >= 1000 and i < #units do
        value /= 1000
        i += 1
    end
    if i == 1 then
        return string.format("%d bytes", value)
    end
    return string.format(if value >= 100 then "%.0f %s" else "%.1f %s", value, units[i])
end

local function remaining(seconds: number): string
    if seconds < 60 then
        return "Less than a minute remaining"
    elseif seconds < 3600 then
        local minutes = math.floor(seconds / 60 + 0.5)
        return string.format("About %d minute%s remaining", minutes, if minutes == 1 then "" else "s")
    end
    local hours, minutes = math.floor(seconds / 3600), math.floor((seconds % 3600) / 60 + 0.5)
    return string.format("About %d hour%s%s remaining", hours, if hours == 1 then "" else "s",
        if minutes > 0 then string.format(", %d minute%s", minutes, if minutes == 1 then "" else "s") else "")
end

local function clock(t: number): string
    return (string.gsub(os.date("%I:%M %p", t), "^0", ""))
end

-- "Today at 11:02 AM", "Yesterday at 6:50 PM", "Dec 14, 2026 at 6:50 PM", like the menu's Latest Backup line.
local function when(t: number): string
    local now = os.time()
    local day = os.date("*t", now)
    local startOfToday = os.time{ year = day.year, month = day.month, day = day.day, hour = 0 }
    if t >= startOfToday then
        return "Today at " .. clock(t)
    elseif t >= startOfToday - 86400 then
        return "Yesterday at " .. clock(t)
    end
    return os.date("%b ", t) .. tostring(tonumber(os.date("%d", t))) .. os.date(", %Y", t) .. " at " .. clock(t)
end

local function ageDays(s): number?
    if s and type(s.last) == "number" then
        return (os.time() - s.last) / 86400
    end
    return nil
end

-- The two lines at the top of the menu: what is happening now, and detail under it.
local function summary(s)
    if not s then
        return "No Time Machine data: add the timemachine-data item to a bar lane", nil, "secondaryForeground"
    elseif s.err then
        return "Time Machine: " .. tostring(s.err), nil, "warning"
    elseif s.run then
        if s.stopping then
            return "Stopping backup…", nil, nil
        elseif s.phase == "Copying" or (type(s.pct) == "number" and s.pct > 0) then
            local line = if type(s.bytes) == "number" and type(s.total) == "number" and s.total > 0
                then string.format("Backing up: %s of %s", bytes(s.bytes), bytes(s.total))
                else "Backing up…"
            return line, if type(s.eta) == "number" then remaining(s.eta) else nil, nil
        end
        return PHASES[s.phase or ""] or "Backing up…", nil, nil
    elseif type(s.last) ~= "number" then
        return "No backups yet", nil, "warning"
    end
    local days = ageDays(s) or 0
    return "Latest Backup: " .. when(s.last), if days > STALE_DAYS then string.format("It has been %d days since the last backup", math.floor(days)) else nil,
        if days > STALE_DAYS then "warning" else nil
end

function render(ctx: Context)
    local s = status(ctx)
    local running = s ~= nil and s.run == true
    local stale = s ~= nil and not running and (s.err ~= nil or type(s.last) ~= "number" or (ageDays(s) or 0) > STALE_DAYS)
    local text, detail = summary(s)
    local props = { onClick = ui.popout }
    props[1] = look.barGlyph(ctx, { name = if stale then "exclamationmark.arrow.circlepath" else "clock.arrow.circlepath",
        color = if running then "accent" elseif stale then "warning" else nil })
    if running and s.pct and s.pct > 0 then
        props[2] = look.text{ text = string.format("%d%%", math.floor(s.pct * 100)), size = 12 * look.scale(ctx), color = "accent" }
    end
    local button = look.bar(ctx, props)
    button.onClick = ui.popout
    button.help = text .. (if detail then "\n" .. detail else "")
    button.opacity = if s == nil then 0.55 else 1
    return button
end

-- Actions go through devglass-timemachine-data's loopback endpoint (shell var timemachine_ep: port + token).
local function post(ctx: Context, path: string)
    local raw = ctx.data.vars.timemachine_ep
    local ok, ep = pcall(json.decode, if type(raw) == "string" then raw else "null")
    if not ok or type(ep) ~= "table" or type(ep.port) ~= "number" or type(ep.token) ~= "string" then
        return nil
    end
    return function()
        omniwm.http({
            url = string.format("http://127.0.0.1:%d%s", ep.port, path), method = "POST",
            headers = { ["X-TimeMachine-Token"] = ep.token, ["Content-Type"] = "application/json" },
            body = "{}", response = "json", timeout = 25,
        }, function(result)
            if not result.ok then
                omniwm.log("timemachine action failed: status=", tostring(result.status), " error=", tostring(result.error))
            end
        end)
    end
end

-- A menu row. The action runs on press; onClick = ui.popout closes the popout (see the widget gotchas notes).
local function item(ctx: Context, path: string, label: string, symbol: string, width: number, enabled: boolean?)
    local on = enabled ~= false
    return ui.row{ w = width - 16, gap = 8, pad = 5, radius = look.radius(8), hover = if on then "accent/0.16" else nil,
        cursor = if on then "pointer" else nil, onPress = if on then post(ctx, path) else nil, onClick = if on then ui.popout else nil,
        ui.symbol{ name = symbol, size = 12, color = if on then "secondaryForeground" else "secondaryForeground/0.5" },
        look.text{ text = label, size = 13, grow = 1, color = if on then nil else "secondaryForeground" } }
end

function popout(ctx: Context)
    local width = math.max(look.width, 300)
    local s = status(ctx)
    local text, detail, color = summary(s)
    local running = s ~= nil and s.run == true
    local head = { w = width - 24, gap = 4, center = false,
        look.text{ text = text, size = 13, weight = "semibold", color = color, maxWidth = width - 24, lines = 2 } }
    if running and not s.stopping and type(s.pct) == "number" and s.pct >= 0 then
        head[#head + 1] = ui.progress{ value = s.pct, w = width - 24, h = 4, color = "accent" }
    end
    if detail then
        head[#head + 1] = look.text{ text = detail, size = 11, color = if color == "warning" then "warning" else "secondaryForeground",
            maxWidth = width - 24, lines = 2 }
    end
    if running and s.dest then
        head[#head + 1] = look.text{ text = "to " .. tostring(s.dest), size = 11, color = "secondaryForeground", maxWidth = width - 24 }
    end
    if s and s.auto == false then
        head[#head + 1] = look.text{ text = "Automatic backups are off", size = 11, color = "secondaryForeground" }
    end
    if s and s.act then
        head[#head + 1] = look.text{ text = "Last action failed: " .. tostring(s.act), size = 11, color = "error", maxWidth = width - 24, lines = 2 }
    end
    local menu = { w = width - 16, gap = 2, center = false,
        if running then item(ctx, "/stop", "Stop Backing Up", "stop.circle", width, not s.stopping)
        else item(ctx, "/start", "Back Up Now", "arrow.clockwise.circle", width, s ~= nil),
        item(ctx, "/browse", "Browse Time Machine Backups", "clock.arrow.circlepath", width, s ~= nil),
        item(ctx, "/settings", "Open Time Machine Settings…", "gearshape", width, s ~= nil) }
    return look.panel(ctx, { w = width + 28,
        ui.column{ w = width, gap = 10, center = false,
            look.group({ w = width, ui.column(head) }),
            look.group({ w = width, ui.column(menu) }) } })
end
