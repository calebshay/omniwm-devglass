-- Coding-agent status for the island, fed by devglass-island-data (shell var agent_state, from Herdr): peeks open when an
-- agent finishes or reports a status other than working/done; the expanded view lists what is running.
local notice = require("../lib/lake/services/notice")
local view = require("../lib/lake/view")

local GREEN, AMBER = "#86efac", "#fbbf24"

local function decode(ctx)
    local raw = ctx.data.vars.agent_state
    if type(raw) ~= "string" then
        return nil
    end
    local value = json.decode(raw)
    return if type(value) == "table" then value else nil
end

-- Click-through: devglass-island-data runs a loopback endpoint (shell var agent_ep: port + token) that raises Herdr and focuses
-- the agent's terminal. Returns a click handler for terminal address `addr`, or nil when there is no address/endpoint.
local function focusAction(ctx, addr, label)
    local raw = ctx.data.vars.agent_ep
    local ep = if type(raw) == "string" then json.decode(raw) else nil
    if (type(addr) ~= "string" and type(label) ~= "string") or type(ep) ~= "table" or type(ep.port) ~= "number" or type(ep.token) ~= "string" then
        return nil
    end
    return function()
        omniwm.http({
            url = string.format("http://127.0.0.1:%d/focus", ep.port), method = "POST",
            headers = { ["X-Island-Token"] = ep.token, ["Content-Type"] = "application/json" },
            body = json.encode(if addr then { a = addr } else { w = label }), response = "json", timeout = 10,
        }, function(result)
            if not result.ok then
                omniwm.log("agents focus failed: status=", tostring(result.status), " error=", tostring(result.error))
            end
        end)
    end
end

local function latest(ctx)
    local data = decode(ctx)
    local items = data and data.items
    return data, if type(items) == "table" then items[1] else nil
end

local function compact(ctx)
    local data = latest(ctx)
    if not data then
        return view.compact(ctx, "terminal.fill", "Agents", view.secondary)
    end
    if (data.wait or 0) > 0 then
        return view.compact(ctx, "exclamationmark.bubble.fill", string.format("%d waiting", data.wait), AMBER)
    elseif (data.work or 0) > 0 then
        return view.compact(ctx, "terminal.fill", string.format("%d working", data.work), GREEN)
    end
    return view.compact(ctx, "terminal.fill", "idle", view.secondary)
end

local function peek(ctx)
    local _, item = latest(ctx)
    local width = math.max(1, math.min(ctx.view.w or 380, 380) - 28)
    local top = (ctx.view.props or {}).top or 32
    if not item then
        return compact(ctx)
    end
    local wait = item.k == "wait"
    return ui.stack{ align = "top",
        view.compact(ctx, if wait then "exclamationmark.bubble.fill" else "checkmark.circle.fill",
            if wait then "needs you" else "finished", if wait then AMBER else GREEN),
        ui.text{ key = "agent-peek", text = item.w, size = 12, weight = "semibold", color = view.foreground,
            maxWidth = width, align = "top", dy = top } }
end

local function expanded(ctx)
    local data = decode(ctx)
    local width = math.max(1, math.min(ctx.view.w or 520, 520) - 48)
    local rows = { gap = 8, align = "top", dy = (ctx.view.props or {}).top or 0, center = false }
    if not data then
        rows[#rows + 1] = ui.text{ text = "Waiting for data…", size = 12, color = view.secondary }
        return ui.column(rows)
    end
    rows[#rows + 1] = ui.text{ text = string.format("%d working · %d waiting · %d agents", data.work or 0, data.wait or 0,
        data.total or 0), size = 13, weight = "semibold", color = view.foreground }
    -- Line budget: the expanded island is ~300 tall and content starts at props.top (below the notch). Every line is
    -- ~16 plus the 8 gap = 24; ~16 is the summary line; 12 is bottom margin. Running agents get priority over history.
    local available = (ctx.view.h or 300) - ((ctx.view.props or {}).top or 0) - 12
    local budget = math.max(2, math.floor((available - 16) / 24))
    local running = data.now or {}
    local items = data.items or {}
    local runShown = math.min(#running, if #items > 0 then math.max(1, budget - 2) else budget)
    if runShown < #running then runShown = math.max(1, runShown - 1) end -- leave room for the "+N more" line
    for index = 1, runShown do
        rows[#rows + 1] = ui.row{ key = "r" .. tostring(index), gap = 8, w = width, radius = 6, hover = "#ffffff18",
            onClick = focusAction(ctx, (data.na or {})[index]), help = "Open in Herdr",
            ui.symbol{ name = "circle.fill", size = 8, color = GREEN },
            ui.text{ text = running[index], size = 12, color = view.foreground, maxWidth = width - 24 } }
    end
    budget -= runShown
    if runShown < #running then
        rows[#rows + 1] = ui.text{ text = string.format("+%d more working", #running - runShown), size = 11, color = view.secondary }
        budget -= 1
    end
    local recentLimit = math.clamp(budget - 1, 0, 4) -- one line goes to the "Recent" label
    if #items > 0 and recentLimit > 0 then
        rows[#rows + 1] = ui.text{ text = "Recent", size = 11, color = view.secondary }
    end
    for index, item in items do
        if index > recentLimit then
            break
        end
        rows[#rows + 1] = ui.row{ key = "a" .. tostring(item.i), gap = 8, w = width, radius = 6, hover = "#ffffff18",
            onClick = focusAction(ctx, item.a, item.w), help = "Open in Herdr",
            ui.symbol{ name = if item.k == "wait" then "exclamationmark.bubble.fill" else "checkmark.circle.fill", size = 13,
                color = if item.k == "wait" then AMBER else GREEN },
            ui.text{ text = item.w .. (if item.k == "wait" then " needs you" else " finished"), size = 12, color = view.secondary,
                maxWidth = width - 24 } }
    end
    return ui.column(rows)
end

local function activity(ctx)
    local data, item = latest(ctx)
    local state = ctx.instance.state
    if data and type(data.seq) == "number" then
        if state.lastSeq ~= nil and data.seq > state.lastSeq then
            notice.emit(ctx.instance, if item then item.k else "agent")
        end
        state.lastSeq = data.seq -- the first value seen is only a baseline
    end
    -- Compact-slot priority vs. music (50 playing, 2 paused): an agent waiting on you beats everything,
    -- working agents beat paused music but not playing music, idle never wins.
    local options = ctx.instance.options
    local priority = if data and (data.wait or 0) > 0 then options.waitingPriority or 100
        else if data and (data.work or 0) > 0 then options.workingPriority or 10 else options.idlePriority or 0
    return { priority = priority, label = if item then item.w else nil, alert = state.notice }
end

return { views = { compact = compact, peek = peek, expanded = expanded }, activity = activity }
