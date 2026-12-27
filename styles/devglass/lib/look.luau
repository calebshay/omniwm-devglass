-- Devglass look: monospace type, glass popout panels, translucent bordered cards,
-- and glass capsules behind bar items.
local base = require("./skin")({ capsules = true })
local glass = require("./glass")

local function text(props)
    if props.font == nil and props.style == nil then
        props.style = "mono"
    end
    if props.color == nil and props.role == "secondary" then
        props.color = "secondaryForeground"
    end
    props.role = nil
    return ui.text(props)
end

-- Herdr agent badge on the workspace that holds Herdr: amber count of agents waiting on you, else green count of
-- agents working, nothing when idle. Numbers come from devglass-island-data (shell var agent_state). Skipped on the focused
-- workspace, where the agents are already in front of you.
local HERDR_BUNDLE = "dev.herdr.app"
local AMBER, GREEN = "#fbbf24", "#86efac"

local function agentBadge(ctx)
    local raw = ctx.data.vars.agent_state
    local data = if type(raw) == "string" then json.decode(raw) else nil
    if type(data) ~= "table" then
        return nil
    end
    local count, color = 0, GREEN
    if (data.wait or 0) > 0 then
        count, color = data.wait, AMBER
    elseif (data.work or 0) > 0 then
        count = data.work
    end
    if count <= 0 then
        return nil
    end
    return ui.row{ align = "topTrailing", dx = 1, dy = -1, h = 12, radius = 6, fill = color,
        ui.box{ w = 3.5, h = 1 },
        ui.text{ text = tostring(count), style = "mono", size = 9, weight = "bold", color = "#000000cc" },
        ui.box{ w = 3.5, h = 1 } }
end

local function hasHerdr(workspace)
    for _, item in ipairs(workspace.windows) do
        if item.bundle == HERDR_BUNDLE then
            return true
        end
    end
    return false
end

return require("./skin")({
    capsules = true,
    base = 30,
    hover = "accent/0.14",
    width = 340,
    barWeight = "medium",
    text = text,
    -- Bar items: the stock capsule, with a native glass body instead of a flat fill.
    bar = function(ctx, props)
        local node = base.bar(ctx, props)
        local style = ctx.data.bar.style
        if style.vertical or not (style.transparent and style.backgrounds) or node.radius == nil then
            return node
        end
        local radius = node.radius
        node.fill = nil
        node.border = nil
        node.borderWidth = nil
        return ui.stack{ h = node.h,
            glass.body("bar-glass", radius),
            node }
    end,
    -- Workspaces strip: one glass capsule behind all workspace pills, with a brighter glass bubble
    -- over the focused workspace (instead of the accent outline).
    workspaceGroup = function(ctx, pills, cells, style, m)
        if m.vertical then
            return nil
        end
        local badge = agentBadge(ctx)
        for index, cell in cells do
            if badge and pills[index] and not cell.workspace.focused and hasHerdr(cell.workspace) then
                local node = pills[index]
                pills[index] = ui.stack{ key = "herdr-" .. tostring(node.key), node, agentBadge(ctx) }
            end
            if cell.workspace.focused and pills[index] then
                local node = pills[index]
                pills[index] = ui.stack{ key = "bubble-" .. tostring(node.key), h = m.across,
                    glass.bubble("workspace-bubble", m.across / 2), node }
            end
        end
        pills.h = m.across
        pills.pad = 2
        -- With per-item capsules each strip gets its own glass; with the long side pills the pill is the glass.
        if style.transparent and style.backgrounds then
            return ui.stack{ h = m.across, glass.body("workspaces-glass", m.across / 2), ui.row(pills) }
        end
        return ui.row(pills)
    end,
    -- Scratchpads: the window icons say which is which; no tray glyph or slot number in front of them.
    scratchpadLabel = function()
        return ui.box{ w = 1, h = 1 }
    end,
    -- Tight pills; windows sharing a scratchpad get the same thin outline as stacked windows in a workspace.
    scratchpadMetrics = function(ctx)
        return { spacing = 7, gap = 0, compactGap = 0, edge = 0, slot = base.px(ctx, "slot") }
    end,
    scratchpadPill = function(pill, scratchpad, _, m)
        pill.border = "foreground/0.3"
        pill.borderWidth = 1
        pill.radius = base.radius(5)
        pill.h = m.slot + 2
        -- The slot number: a small dim digit in the bottom-right corner of the last icon (no extra width).
        local last = #pill - 1
        if last >= 1 and pill[last] then
            pill[last] = ui.stack{ w = m.slot, h = m.slot,
                pill[last],
                ui.text{ text = scratchpad.name, size = 8, weight = "bold", style = "mono", color = "foreground/0.7",
                    align = "bottomTrailing", dx = -1, dy = 1 } }
        end
    end,
    -- The focused app: a soft white glow (the accent glow is off).
    windowIcon = function(icon, glyph, item)
        if item.focused then
            glyph.shadow = "foreground"
            glyph.shadowRadius = 6
        end
    end,
    -- No flat fills inside the glass: the strip capsule and the focused bubble are the only layers.
    workspacePill = function(pill)
        pill.fill = nil
    end,
    -- Floating windows group, drawn without its own backing.
    floatingGroup = function(icons, style, m)
        if m.vertical then
            return nil
        end
        local thickness = math.max(16, m.item - 2)
        local symbol = math.max(10, m.icon * 0.58)
        local group = { gap = 3, h = thickness,
            ui.box{ w = 2, h = 1 },
            ui.symbol{ name = "rectangle.on.rectangle", size = symbol, w = symbol, h = symbol, weight = "medium",
                color = "secondaryForeground" } }
        for _, icon in ipairs(icons) do
            group[#group + 1] = icon
        end
        group[#group + 1] = ui.box{ w = 2, h = 1 }
        return ui.row(group), 4 + symbol + #icons * m.slot + (#icons + 2) * 3
    end,
    panel = function(ctx, props)
        props.pad = props.pad or 14
        props.gap = props.gap or 12
        props.radius = 22
        props.material = "glass"
        props.border = "accent/0.22"
        props.borderWidth = 1
        props.center = false
        return ui.column(props)
    end,
    -- Cards inside popouts: a native glass body behind the content, so every popout matches.
    group = function(props)
        props.pad = props.pad or 12
        props.gap = props.gap or 8
        props.center = false
        local width = props.w
        props.fill = "#00000000"
        return ui.stack{ w = width, glass.body(nil, 14), ui.column(props) }
    end,
    commandPalettePanel = function(_, props)
        props.radius = 26
        props.material = "glass"
        props.border = "accent/0.30"
        props.borderWidth = 1
        props.center = false
        return ui.column(props)
    end,
})
