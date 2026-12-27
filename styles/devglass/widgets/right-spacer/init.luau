-- Dynamic spacer: fills whatever bar room the workspaces strip leaves unused.
-- bar.workspacesRoom = (budget shared by strip + this spacer) - (this spacer's width),
-- so budget = room + our previous width. strip width is estimated using the same
-- metrics as default/widgets/workspaces (pills indicator, labels on, no column groups).
local DEBUG = false
local MARGIN = 6 -- keep room >= strip so the workspaces widget never enters "tight" mode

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

function render(ctx)
    local room = ctx.data.bar.workspacesRoom
    if room == nil then
        return ui.row{ w = 400 }
    end
    local previous = ctx.state.spacerWidth or 0
    local budget = room + previous
    local strip = stripWidth(ctx)
    local w = math.max(0, math.floor(budget - strip - MARGIN))
    if math.abs(w - previous) >= 1 then
        ctx.state.spacerWidth = w
    end
    if DEBUG then
        return ui.row{ w = w, ui.text{ text = string.format("s%d B%d w%d", strip, budget, w), size = 11, color = "#ff3030" } }
    end
    return ui.row{ w = w }
end
