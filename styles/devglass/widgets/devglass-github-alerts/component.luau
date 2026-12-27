-- GitHub Alerts for the island, fed by devglass-github-data (shell var github_alerts): peeks open when a PR newly asks for your
-- review or when the CI of one of your PRs turns failing; the expanded view lists recent events (click to open).
local notice = require("../lib/lake/services/notice")
local view = require("../lib/lake/view")

local RED, BLUE, GREEN = "#f87171", "#60a5fa", "#86efac"

local function decode(ctx)
    local raw = ctx.data.vars.github_alerts
    if type(raw) ~= "string" then
        return nil
    end
    local value = json.decode(raw)
    return if type(value) == "table" then value else nil
end

local function kindInfo(kind)
    if kind == "fail" then
        return "xmark.octagon.fill", RED, "CI failing"
    end
    return "eye.fill", BLUE, "Review requested"
end

local function age(ts)
    if type(ts) ~= "number" then
        return ""
    end
    local d = os.time() - ts
    if d < 90 then return "now" elseif d < 3600 then return string.format("%dm", d // 60)
    elseif d < 86400 then return string.format("%dh", d // 3600) end
    return string.format("%dd", d // 86400)
end

local function openPR(item)
    return function()
        omniwm.open(string.format("https://github.com/%s/pull/%d", item.r, item.n))
    end
end

local function latest(ctx)
    local data = decode(ctx)
    local items = data and data.items
    return data, if type(items) == "table" then items[1] else nil
end

local function compact(ctx)
    local data, item = latest(ctx)
    if not data then
        return view.compact(ctx, "arrow.triangle.pull", "PRs", view.secondary)
    end
    if (data.fail or 0) > 0 then
        return view.compact(ctx, "xmark.octagon.fill", string.format("%d failing", data.fail), RED)
    elseif (data.rev or 0) > 0 then
        return view.compact(ctx, "eye.fill", string.format("%d to review", data.rev), BLUE)
    end
    return view.compact(ctx, "checkmark.circle.fill", "PRs clear", GREEN)
end

local function peek(ctx)
    local _, item = latest(ctx)
    local width = math.max(1, math.min(ctx.view.w or 380, 380) - 28)
    local top = (ctx.view.props or {}).top or 32
    if not item then
        return compact(ctx)
    end
    local icon, color, words = kindInfo(item.k)
    return ui.stack{ align = "top", view.compact(ctx, icon, words, color),
        ui.column{ key = "pr-peek", gap = 3, w = width, align = "top", dy = top, center = false,
            ui.text{ text = item.t, size = 12, weight = "semibold", color = view.foreground, maxWidth = width },
            ui.text{ text = string.format("%s #%d", item.r, item.n), size = 11, color = view.secondary, maxWidth = width } } }
end

local function expanded(ctx)
    local data = decode(ctx)
    local width = math.max(1, math.min(ctx.view.w or 520, 520) - 48)
    local rows = { gap = 10, align = "top", dy = (ctx.view.props or {}).top or 0, center = false }
    local summary = if data then string.format("%d to review · %d failing", data.rev or 0, data.fail or 0) else "No GitHub data: add the github-data item to a bar lane"
    rows[#rows + 1] = ui.text{ text = summary, size = 13, weight = "semibold", color = view.foreground }
    local items = data and (data.open or data.items) or {}
    if #items == 0 then
        rows[#rows + 1] = ui.text{ text = "Nothing needs you", size = 12, color = view.secondary }
    end
    -- Only as many rows as fit below the notch: the expanded island is ~300 tall and content starts at props.top.
    -- Row ~39 (two text lines + padding) + 10 gap; ~26 for the summary line and its gap; 12 of bottom margin.
    local available = (ctx.view.h or 300) - ((ctx.view.props or {}).top or 0) - 12
    local limit = math.clamp(math.floor((available - 26) / 49), 1, 5)
    for index, item in items do
        if index > limit then
            break
        end
        local icon, color, words = kindInfo(item.k)
        rows[#rows + 1] = ui.row{ key = "e" .. item.r .. "#" .. tostring(item.n), gap = 10, w = width, pad = 4, radius = 10, hover = "#ffffff18",
            onClick = openPR(item), help = "Open on GitHub",
            ui.symbol{ name = icon, size = 15, color = color },
            ui.column{ gap = 2, center = false, grow = 1,
                ui.text{ text = item.t, size = 12, color = view.foreground, maxWidth = width - 90 },
                ui.text{ text = string.format("%s #%d · %s", item.r, item.n, words), size = 11, color = view.secondary,
                    maxWidth = width - 90 } },
            ui.text{ text = age(item.ts), size = 11, color = view.secondary } }
    end
    return ui.column(rows)
end

local function activity(ctx)
    local data, item = latest(ctx)
    local state = ctx.instance.state
    if data and type(data.seq) == "number" then
        if state.lastSeq ~= nil and data.seq > state.lastSeq then
            notice.emit(ctx.instance, if item then item.k else "pr")
        end
        state.lastSeq = data.seq -- the first value seen is only a baseline
    end
    return { priority = ctx.instance.options.priority or 0, label = if item then item.t else nil, alert = state.notice }
end

return { views = { compact = compact, peek = peek, expanded = expanded }, activity = activity }
