-- Tailscale: bar icon (dimmed when the tailnet is down) and a popout listing this machine and its peers.
-- Reads the devglass-tailscale-data widget's shell var (tailscale_status), so it runs no commands itself. Add the
-- devglass-tailscale-data item to a bar lane to feed it. Clicking a row copies that machine's Tailscale IP.

local look = require("../lib/look")

local function status(ctx: Context)
    local raw = ctx.data.vars.tailscale_status
    if type(raw) ~= "string" then
        return nil
    end
    local ok, value = pcall(json.decode, raw)
    return if ok and type(value) == "table" then value else nil
end

local STATES = { Stopped = "Tailscale is stopped", NeedsLogin = "Needs login", NeedsMachineAuth = "Waiting for admin approval",
    Starting = "Starting…", NoState = "Starting…" }

local function summary(s)
    if not s then
        return "No Tailscale data: add the tailscale-data item to a bar lane", "secondaryForeground"
    elseif s.state == "Running" then
        return if s.exit then "Connected · exit node " .. s.exit else "Connected", nil
    elseif s.state == "missing" or s.state == "error" then
        return "Tailscale: " .. tostring(s.err or s.state), "warning"
    end
    return STATES[s.state] or tostring(s.state), "warning"
end

function render(ctx: Context)
    local s = status(ctx)
    local up = s ~= nil and s.state == "Running"
    local text, color = summary(s)
    local props = { onClick = ui.popout }
    props[1] = look.barGlyph(ctx, { name = if s and s.exit then "network.badge.shield.half.filled" else "network" })
    if up and s.exit then
        props[2] = look.text{ text = s.exit, size = 12 * look.scale(ctx), color = "accent" }
    end
    local button = look.bar(ctx, props)
    button.onClick = ui.popout
    button.help = text
    button.opacity = if up then 1 else 0.55
    return button
end

-- Actions go through devglass-tailscale-data's loopback endpoint (shell var tailscale_ep: port + token).
local function post(ctx: Context, path: string, body)
    local raw = ctx.data.vars.tailscale_ep
    local ok, ep = pcall(json.decode, if type(raw) == "string" then raw else "null")
    if not ok or type(ep) ~= "table" or type(ep.port) ~= "number" or type(ep.token) ~= "string" then
        return nil
    end
    return function()
        omniwm.http({
            url = string.format("http://127.0.0.1:%d%s", ep.port, path), method = "POST",
            headers = { ["X-Tailscale-Token"] = ep.token, ["Content-Type"] = "application/json" },
            body = json.encode(body), response = "json", timeout = 25,
        }, function(result)
            if not result.ok then
                omniwm.log("tailscale action failed: status=", tostring(result.status), " error=", tostring(result.error))
            end
        end)
    end
end

local function openAdmin(_ctx: Context)
    omniwm.open("https://login.tailscale.com/admin/machines")
end

local lastCopy, lastCopyAt = nil, 0

local function copyIP(ip: string)
    return function(_ctx: Context)
        local now = os.clock()
        if ip == lastCopy and now - lastCopyAt < 1 then
            return
        end
        lastCopy, lastCopyAt = ip, now
        omniwm.clipboard.copy(ip)
    end
end

local function machine(name: string, ip: string, detail: string, online: boolean, width: number, tag: string?, exitAction)
    local row = { w = width - 24, gap = 8, pad = 4, radius = look.radius(8), hover = "accent/0.16", cursor = "pointer",
        onPress = copyIP(ip), onClick = ui.popout, help = "Copy " .. ip,
        ui.symbol{ name = "circle.fill", size = 8, color = if online then "success" else "secondaryForeground" },
        ui.column{ gap = 2, center = false, grow = 1,
            look.text{ text = name, size = 13, maxWidth = width - 120, color = if online then nil else "secondaryForeground" },
            look.text{ text = ip .. (if detail ~= "" then " · " .. detail else ""), size = 11, color = "secondaryForeground",
                maxWidth = width - 120 } } }
    if tag then
        row[#row + 1] = ui.stack{ pad = 3, radius = look.radius(6), hover = "accent/0.24", cursor = "pointer",
            onClick = exitAction, help = if exitAction then (if tag == "exit node" then "Stop using as exit node" else "Use as exit node") else nil,
            look.text{ text = tag, size = 11, weight = "semibold", color = if tag == "exit node" then "accent" else "secondaryForeground" } }
    end
    row[#row + 1] = ui.symbol{ name = "doc.on.doc", size = 11, color = "secondaryForeground" }
    return ui.row(row)
end

-- Toggle switch (the API has none): a pill track with a knob that sits right when connected.
local function switch(ctx: Context, s)
    local on = s ~= nil and s.state == "Running"
    local track = { w = 40, h = 24, pad = 3, radius = 12, gap = 0, cursor = "pointer", center = true,
        fill = if on then "accent" else "secondaryForeground/0.35",
        onClick = post(ctx, "/connect", { on = not on }),
        help = if on then "Connected · click to disconnect" else "Click to connect" }
    if on then
        track[#track + 1] = ui.box{ grow = 1, h = 1 }
    end
    track[#track + 1] = ui.box{ w = 18, h = 18, radius = 9, fill = "#ffffff" }
    if not on then
        track[#track + 1] = ui.box{ grow = 1, h = 1 }
    end
    return ui.row(track)
end

-- Exit node selector: a row showing the current choice that expands into None plus every peer that offers to be an
-- exit node. With no candidates it says so (a node must advertise itself and be approved in the Tailscale admin).
local function exitSelector(ctx: Context, s, width: number)
    local candidates = {}
    for _, peer in s.peers or {} do
        if peer.xo then
            candidates[#candidates + 1] = peer
        end
    end
    local open = ctx.state.exitOpen == true and #candidates > 0
    local header = ui.row{ w = width - 16, gap = 8, pad = 4, radius = look.radius(8), cursor = if #candidates > 0 then "pointer" else nil,
        hover = if #candidates > 0 then "accent/0.16" else nil,
        onClick = if #candidates > 0 then function(root: Context) root.state.exitOpen = not (root.state.exitOpen == true) end else nil,
        help = if #candidates > 0 then "Choose an exit node" else "No peer offers to be an exit node. Advertise one with tailscale set --advertise-exit-node and approve it in the admin console.",
        ui.symbol{ name = "arrow.triangle.branch", size = 12, color = "secondaryForeground" },
        look.text{ text = "Exit node", size = 13, grow = 1 },
        look.text{ text = if s.exit then s.exit elseif #candidates > 0 then "None" else "None available", size = 12,
            color = if s.exit then "accent" else "secondaryForeground" },
        if #candidates > 0 then ui.symbol{ name = if open then "chevron.up" else "chevron.down", size = 10, color = "secondaryForeground" } else ui.box{ w = 0, h = 0 } }
    local body = { w = width - 16, gap = 2, center = false, header }
    if open then
        local function choice(name: string, label: string, active: boolean)
            return ui.row{ w = width - 16, gap = 8, pad = 4, radius = look.radius(8), hover = "accent/0.16", cursor = "pointer",
                onPress = post(ctx, "/exit", { node = name }), onClick = ui.popout,
                ui.box{ w = 12, h = 12, ui.symbol{ name = if active then "checkmark" else "circle", size = 10,
                    color = if active then "accent" else "secondaryForeground" } },
                look.text{ text = label, size = 13, grow = 1, color = if active then "accent" else nil } }
        end
        body[#body + 1] = choice("", "None", s.exit == nil)
        for _, peer in candidates do
            body[#body + 1] = choice(peer.n, peer.n, peer.x == true)
        end
    end
    return look.group({ w = width, ui.column(body) })
end

function popout(ctx: Context)
    local width = math.max(look.width, 340)
    local s = status(ctx)
    local text, color = summary(s)
    local rows = { w = width, gap = 10, center = false,
        ui.row{ w = width, gap = 8, look.text{ text = "Tailscale", size = 14, weight = "semibold", grow = 1 },
            look.text{ text = if s and s.net and s.net ~= "" then s.net else "", size = 12, color = "secondaryForeground",
                maxWidth = width - 150 },
            ui.stack{ pad = 4, radius = look.radius(6), hover = "accent/0.20", cursor = "pointer",
                onPress = openAdmin, onClick = ui.popout, help = "Open the Tailscale admin console",
                ui.symbol{ name = "arrow.up.right.square", size = 13, color = "secondaryForeground" } } },
        ui.row{ w = width, gap = 8,
            look.text{ text = text, size = 12, color = color or "secondaryForeground", maxWidth = width - 110, lines = 2, grow = 1 },
            switch(ctx, s) } }
    if s and s.act then
        rows[#rows + 1] = look.text{ text = "Last action failed: " .. tostring(s.act), size = 11, color = "error", maxWidth = width - 24, lines = 2 }
    end
    if s and type(s.health) == "table" then
        for _, warning in s.health do
            rows[#rows + 1] = look.text{ text = tostring(warning), size = 11, color = "warning", maxWidth = width - 24, lines = 4 }
        end
    end
    if s and s.state == "Running" then
        rows[#rows + 1] = exitSelector(ctx, s, width)
        local list = { w = width, gap = 2, center = false }
        local me = s.self or {}
        list[#list + 1] = machine(tostring(me.n or "This machine"), tostring(me.ip or ""), "this machine", true, width, nil)
        local online = 0
        for _, peer in s.peers or {} do
            if peer.on then
                online += 1
            end
            list[#list + 1] = machine(tostring(peer.n), tostring(peer.ip), tostring(peer.os or ""), peer.on == true, width,
                if peer.x then "exit node" else nil, nil)
        end
        rows[#rows + 1] = look.text{ text = string.format("%d of %d peers online", online, #(s.peers or {})), size = 11,
            color = "secondaryForeground" }
        local ROW, LIMIT = 42, 440 -- estimated row height; the list scrolls only past LIMIT
        local box = { w = width - 24, gap = 2, center = false }
        if #list * ROW > LIMIT then
            box.h, box.scroll = LIMIT, true
        end
        for _, entry in ipairs(list) do -- ipairs: `list` also holds w/gap/center, which are not rows
            box[#box + 1] = entry
        end
        rows[#rows + 1] = look.group({ w = width, ui.column(box) })
    end
    return look.panel(ctx, { w = width + 28, ui.column(rows) })
end
