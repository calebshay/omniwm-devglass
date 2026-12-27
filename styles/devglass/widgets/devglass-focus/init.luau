-- Focus: shows the active macOS Focus in the bar and switches it from the popout.
-- State comes from the devglass-focus-data component's provider.py (shell vars); a click POSTs to that helper's
-- loopback endpoint, which runs the Shortcut named "Focus: <name>" (or "Focus: Off").

local look = require("../lib/look")

-- One symbol per Focus, chosen by name. Apple's own symbol names for some modes (for example Mindfulness)
-- are custom or not available here and draw nothing, so these take priority; unknown (custom) Focus modes
-- fall back to the symbol macOS reports, then to a moon.
local ICONS = {
    ["work"] = "briefcase.fill", ["personal"] = "person.fill", ["driving"] = "car.fill",
    ["sleep"] = "bed.double.fill", ["do not disturb"] = "moon.fill", ["reduce interruptions"] = "bell.slash.fill",
    ["mindfulness"] = "leaf.fill", ["gaming"] = "gamecontroller.fill", ["reading"] = "book.fill",
    ["fitness"] = "figure.run",
}

local function iconFor(mode)
    return ICONS[string.lower(mode.n or "")] or mode.i or "moon"
end

local function decode(raw)
    if type(raw) ~= "string" then
        return nil
    end
    local value = json.decode(raw)
    return if type(value) == "table" then value else nil
end

local function model(ctx: Context)
    local vars = ctx.data.vars
    local state = decode(vars.focus_state)
    local ep = decode(vars.focus_ep)
    local m = { state = state, ep = ep, modes = {}, active = nil, err = nil }
    if state then
        m.err = if type(state.err) == "string" then state.err else nil
        for _, mode in state.modes or {} do
            m.modes[#m.modes + 1] = mode
            if mode.a == true and not m.active then
                m.active = mode
            end
        end
    end
    return m
end

local function post(ctx: Context, path: string, body, busy: string, onResult)
    local m = model(ctx)
    local st = ctx.state
    if st.busy or not m.ep or type(m.ep.port) ~= "number" or type(m.ep.token) ~= "string" then
        return
    end
    st.busy = busy
    st.msg, st.info = nil, nil
    local handle = omniwm.http({
        url = string.format("http://127.0.0.1:%d%s", m.ep.port, path), method = "POST",
        headers = { ["X-Focus-Token"] = m.ep.token, ["Content-Type"] = "application/json" },
        body = json.encode(body), response = "json", timeout = 90,
    }, function(result)
        omniwm.log("focus ", path, " ", busy, ": ok=", tostring(result.ok), " status=", tostring(result.status),
            " error=", tostring(result.error))
        st.busy = nil
        local data = type(result.json) == "table" and result.json or nil
        local message = if data and type(data.msg) == "string" then data.msg else nil
        if not result.ok then
            st.msg = message
                or (if result.error == "network_not_approved" then "Allow localhost access in Settings > Network & Permissions"
                    else "Request failed (" .. tostring(result.error) .. ")")
        else
            onResult(message)
        end
    end)
    if not handle then
        st.busy = nil
        st.msg = "Could not start the request"
    end
end

local function switchTo(name: string)
    return function(ctx: Context)
        post(ctx, "/switch", { name = name }, name, function(message)
            ctx.state.info, ctx.state.infoAt = message, os.time()
        end)
    end
end

-- Generates the missing "Focus: <name>" Shortcuts and opens them in Shortcuts to be added.
local function setupShortcuts(ctx: Context)
    post(ctx, "/setup", {}, "setup", function(message)
        ctx.state.info, ctx.state.infoAt = message, os.time()
    end)
end

-- Scripting hooks:
--   omniwmctl shell trigger focus switch "<Focus name>"   (or "Off")
--   omniwmctl shell trigger focus toggle "<Focus name>"   turns it off when it is the active Focus, otherwise on
function trigger(ctx: Context, event)
    if type(event.value) ~= "string" then
        return
    end
    if event.name == "switch" then
        switchTo(event.value)(ctx)
    elseif event.name == "toggle" then
        local m = model(ctx)
        local active = false
        for _, mode in m.modes do
            if mode.n == event.value and mode.a == true then
                active = true
            end
        end
        switchTo(if active then "Off" else event.value)(ctx)
    end
end

function render(ctx: Context)
    local m = model(ctx)
    local scale = look.scale(ctx)
    local props = { onClick = ui.popout }
    local symbol = if m.active then iconFor(m.active) else "moon"
    -- Accent when a Focus is on, warning when it cannot be read, dimmed when none is on.
    props[1] = look.barGlyph(ctx, { name = symbol,
        color = if m.active then "accent" elseif m.err then "warning" else "secondaryForeground",
        opacity = if m.active or m.err then nil else 0.45 })
    local button = look.bar(ctx, props)
    button.onClick = ui.popout
    button.help = if m.err then m.err elseif m.active then "Focus: " .. m.active.n .. " · click to change" else "No Focus active · click to choose"
    return button
end

local function modeRow(mode, width: number, busy)
    local label = mode.n
    local detail = if mode.s then nil else "needs a shortcut: click to set up"
    local active = mode.a == true
    return ui.row{ w = width - 24, gap = 8, pad = 4, radius = look.radius(8), hover = "accent/0.16", cursor = "pointer",
        opacity = if mode.s then nil else 0.6,
        onClick = if mode.s then switchTo(if active then "Off" else (mode.name or mode.n)) else setupShortcuts,
        help = if active then "Turn off " .. label else "Turn on " .. label,
        ui.symbol{ name = iconFor(mode), size = 15, color = if active then "accent" else "secondaryForeground" },
        ui.column{ gap = 2, center = false, grow = 1,
            look.text{ text = label, size = 13, weight = if active then "semibold" else "regular", maxWidth = width - 90 },
            if detail then look.text{ text = detail, size = 11, color = "secondaryForeground", maxWidth = width - 90 } else nil },
        if busy == (mode.name or mode.n) or (active and busy == "Off") then ui.symbol{ name = "arrow.triangle.2.circlepath", size = 12, color = "accent" }
        elseif active then ui.symbol{ name = "checkmark", size = 12, color = "accent" } else ui.box{ w = 12, h = 1 } }
end

function popout(ctx: Context)
    local width = math.max(look.width, 340)
    local m = model(ctx)
    local st = ctx.state
    local rows = { w = width, gap = 12, center = false,
        look.text{ text = "Focus", size = 14, weight = "semibold" } }
    local missing = 0
    if not m.state then
        rows[#rows + 1] = look.text{ text = "No data yet. Is the focus-data helper approved and running?", size = 12,
            color = "secondaryForeground", maxWidth = width - 24 }
    elseif m.err then
        rows[#rows + 1] = look.text{ text = m.err, size = 12, color = "warning", maxWidth = width - 24, lines = 3 }
    elseif #m.modes == 0 then
        rows[#rows + 1] = look.text{ text = "No Focus modes found.", size = 12, color = "secondaryForeground" }
    else
        local group = { w = width }
        for _, mode in m.modes do
            group[#group + 1] = modeRow(mode, width, st.busy)
        end
        if m.active then
            local off = { name = "Off", n = "Turn off Focus", i = "moon.zzz", s = m.state.off == true, a = false }
            group[#group + 1] = modeRow(off, width, st.busy)
        end
        rows[#rows + 1] = look.group(group)
        missing = if m.state.off == true then 0 else 1
        for _, mode in m.modes do
            if mode.s ~= true then
                missing += 1
            end
        end
        if missing > 0 then
            rows[#rows + 1] = look.group({ w = width,
                ui.row{ w = width - 24, gap = 8, pad = 4, radius = look.radius(8), hover = "accent/0.16", cursor = "pointer",
                    onClick = setupShortcuts, help = "Create the missing Focus shortcuts and open them in Shortcuts",
                    ui.symbol{ name = if st.busy == "setup" then "arrow.triangle.2.circlepath" else "wand.and.stars", size = 15,
                        color = "accent" },
                    ui.column{ gap = 2, center = false, grow = 1,
                        look.text{ text = "Set up Focus shortcuts", size = 13, weight = "semibold" },
                        look.text{ text = string.format("%d missing: Shortcuts will ask you to add each", missing), size = 11,
                            color = "secondaryForeground", maxWidth = width - 90 } } } })
        end
    end
    local note = st.msg or (m.state and type(m.state.msg) == "string" and m.state.msg) or nil
    if note then
        rows[#rows + 1] = look.text{ text = note, size = 11, color = "warning", maxWidth = width - 24, lines = 3 }
    end
    -- Setup/switch hints are only relevant while a shortcut is still missing, and expire after two minutes.
    if st.info and missing > 0 and os.time() - (st.infoAt or 0) < 120 then
        rows[#rows + 1] = look.text{ text = st.info, size = 11, color = "secondaryForeground", maxWidth = width - 24, lines = 3 }
    end
    return look.panel(ctx, { w = width + 28, ui.column(rows) })
end
