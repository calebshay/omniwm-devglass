local policy = require("../lib/lake/policy")
local slots = require("../lib/lake/slots")
local motion = require("../lib/lake/motion")
local intent = require("../lib/lake/intent")
local settings = require("../lib/lake/settings")
local preferences = require("../lib/lake/preferences")
local attention = require("../lib/lake/attention")
local layout = require("../lib/lake/layout")

interval = 1
-- The side bubble sits inside the right bar pill, centered on the bar's height (see `bubbleDY` below); this tucks it
-- slightly toward the pill's left cap so its left inset matches the top and bottom ones.
local SECONDARY_NUDGE_X = 2

local function choose(ctx, id)
    attention.dismiss(ctx.state)
    ctx.state.primary = id
    ctx.state.navigationPage = nil
    ctx.state.motion = "promotion"
end

local function openSettings(ctx)
    intent.activate(ctx, "settings")
end

local function closeSettings(ctx)
    ctx.state.settingsOpen = false
end

-- Bar widgets cannot see the island's mode, so while it is expanded the island tells island-data (loopback endpoint
-- published as the shell var agent_ep) how far it reaches past the notch; the provider folds that into island_layout
-- and the pills pull back. Sent only when the value changes (or the helper restarted and published a new endpoint).
local function reportReach(ctx, island, geometry, expanded)
    if not island.notch then
        return
    end
    local raw = ctx.data.vars and ctx.data.vars.agent_ep
    local ep = if type(raw) == "string" then json.decode(raw) else nil
    if type(ep) ~= "table" or type(ep.port) ~= "number" or type(ep.token) ~= "string" then
        return
    end
    local reach = if expanded then math.max(0, math.floor((geometry.width - geometry.gap) / 2)) else 0
    local key = raw .. ":" .. tostring(reach)
    local state = ctx.state
    if state.reachKey == key then
        return
    end
    state.reachKey = key
    omniwm.http({
        url = string.format("http://127.0.0.1:%d/reach", ep.port), method = "POST",
        headers = { ["X-Island-Token"] = ep.token, ["Content-Type"] = "application/json" },
        body = json.encode({ reach = reach }), response = "json", timeout = 5,
    }, function(result)
        if not result.ok then
            state.reachKey = nil -- retried on a later render
            omniwm.log("island reach failed: status=", tostring(result.status), " error=", tostring(result.error))
        end
    end)
end

function render(ctx)
    local island = ctx.data.island
    if island and ctx.state.settingsOpen then return settings.render(ctx, island, closeSettings) end
    local entries = policy.select(ctx)
    if not island then
        local row = { gap = 8 }
        for _, entry in entries do
            row[#row + 1] = ui.component{ id = entry.id, view = preferences.view(ctx, entry.widget, "compact") }
        end
        return ui.row(row)
    end
    local attentionID, attentionMode, accepts = attention.update(ctx, entries)
    local mode = attentionMode or intent.mode(ctx.state)
    local expanded = mode == "expanded"
    local geometry = slots.geometry(island, mode, preferences.value(ctx, "width"), if preferences.value(ctx, "compactWings") then layout.WING else 0)
    reportReach(ctx, island, geometry, expanded)
    local tree = { w = island.size.w, h = island.size.h, align = "top" }
    -- The bar is as tall as the notch (geometry.top): center the 32pt bubble on it instead of hugging the top edge.
    local bubbleDY = if island.notch then math.max(0, (geometry.top - 32) / 2) else 0
    local panel
    local primaryEntry, secondaryEntry = policy.placed(entries, expanded)
    if attentionID then
        for _, entry in entries do if entry.id == attentionID then primaryEntry = entry; break end end
        if secondaryEntry == primaryEntry then secondaryEntry = nil end
    end
    local peeking = mode == "peek" and primaryEntry and preferences.hasView(ctx, primaryEntry.widget, "peek")
    -- compactWings off: at rest the island is only the physical notch. It is exactly the notch wide (see slots),
    -- invisible (near-zero alpha keeps it hit-testable for hover/click/drop) and its widgets draw nothing.
    local hidden = mode == "compact" and not preferences.value(ctx, "compactWings")
    for index, entry in { primaryEntry, secondaryEntry } do
        local primary = index == 1
        if hidden and not primary then continue end
        local anim = if ctx.state.motion == "promotion" then motion.promotion
            else if expanded then preferences.expandedMotion(ctx) else motion.shape[mode]
        local radius = if primary and expanded then preferences.value(ctx, "radius") else 16
        local component = ui.component{ id = entry.id,
            view = preferences.view(ctx, entry.widget, if primary and expanded then "expanded" else if primary and peeking then "peek" else "compact"),
            w = if primary then geometry.width else 80, h = if primary then geometry.height else 32,
            align = "top", dx = if primary then 0 else geometry.secondaryX - SECONDARY_NUDGE_X, dy = if primary then 0 else bubbleDY,
            fill = if hidden then "#00000001"
                else if preferences.value(ctx, "appearance") == "solid" then preferences.color(ctx, "backgroundColor") else nil,
            material = if not hidden and preferences.value(ctx, "appearance") == "translucent" then "ultraThin" else nil,
            radius = radius, color = "#ffffff",
            accepts = if primary and #accepts > 0 then accepts else nil,
            onDropHover = if primary and #accepts > 0 then function() end else nil,
            animate = anim,
            pressScale = if primary then 0.99 else 0.96, pressAnimate = motion.feedback,
            hoverDelay = preferences.value(ctx, "hoverDelay"), hoverGrace = preferences.value(ctx, "hoverGrace"),
            -- With the wings off the peek panel would open over the bar pills, so hover does nothing; click and alerts still open it.
            onHover = if primary and preferences.value(ctx, "hoverPreview") and preferences.value(ctx, "compactWings") then intent.hover else nil,
            focusable = primary, focusRing = false,
            keys = if primary then { "left", "right", "escape" } else nil,
            onKey = if primary then function(root, event) intent.key(root, event, entry.id) end else nil,
            onOutsidePress = if primary and expanded then intent.collapse else nil,
            gesture = if primary and expanded then intent.swipe(ctx) else nil,
            onGesture = if primary and expanded and preferences.value(ctx, "swipeTarget") ~= "none" then
                function(root, event) intent.gesture(root, event, entry.id) end else nil,
            props = { notchGap = if primary and not expanded then geometry.gap else 0,
                top = if primary and expanded then geometry.top + 8 else if primary and peeking then geometry.compactHeight else 0, secondary = not primary, hidden = hidden and primary },
            onClick = if primary and preferences.value(ctx, "clickTarget") == "none" then nil else function(root)
                if primary then intent.activate(root, preferences.value(root, "clickTarget"), entry.id) else choose(root, entry.id) end
            end, onRightClick = if primary and preferences.value(ctx, "rightClickTarget") ~= "none" then function(root)
                intent.activate(root, preferences.value(root, "rightClickTarget"), entry.id)
            end else nil }
        local content = rawget(component, 1)
        if content and rawget(content, "mask") ~= true then
            if rawget(content, "appear") == nil then rawset(content, "appear", motion.appear) end
            if rawget(content, "exit") == nil then rawset(content, "exit", motion.exit) end
        end
        if primary then panel = component end
        tree[#tree + 1] = component
    end
    if not panel then
        tree[#tree + 1] = ui.box{ w = geometry.width, h = 32, fill = if hidden then "#00000001" else preferences.color(ctx, "backgroundColor"),
            radius = 16, align = "top", onClick = openSettings, onRightClick = openSettings, pressScale = 0.98,
            if hidden then nil else ui.text{ text = "Customize island", size = 11, color = "#a1a1aa" } }
    elseif mode == "peek" and not peeking then
        panel[#panel + 1] = ui.text{ key = "preview", text = primaryEntry.label or primaryEntry.title,
            size = 12, color = "#d4d4d8", maxWidth = math.max(1, geometry.width - 28),
            align = "top", dy = geometry.compactHeight + 10, animate = motion.content,
            appear = motion.appear, exit = motion.exit }
    elseif expanded then
        -- Navigation lives in the bands beside the notch (tabs on the left, Widgets on the right), so the body can start
        -- right under the notch instead of below a navigation row.
        local side = math.max(1, (geometry.width - geometry.gap) / 2)
        local bandDX = geometry.gap / 2 + side / 2
        local bandDY = math.max(0, (geometry.top - 28) / 2)
        local tabWidth, tabGap, chevron = 30, 3, 18
        -- Tabs keep their configured order; `entries` is sorted by priority with the open component first.
        local ordered = table.clone(entries)
        table.sort(ordered, function(a, b) return a.index < b.index end)
        local fit = math.max(1, math.floor((side - 12 + tabGap) / (tabWidth + tabGap)))
        local pageSize = if #ordered <= fit then fit else math.max(1, math.floor((side - 12 - 2 * chevron + tabGap) / (tabWidth + tabGap)))
        local selectedIndex = 1
        for index, entry in ordered do if entry.id == primaryEntry.id then selectedIndex = index; break end end
        local pages = math.max(1, math.ceil(#ordered / pageSize))
        local page = math.clamp(ctx.state.navigationPage or math.ceil(selectedIndex / pageSize), 1, pages)
        local tabs = { key = "navigation", gap = tabGap, align = "top", dx = -bandDX, dy = bandDY,
            appear = motion.appear, exit = motion.exit }
        if pages > 1 then
            tabs[#tabs + 1] = ui.stack{ key = "previous-page", w = chevron, h = 28, radius = 9, hover = "#ffffff18",
                onClick = function(root) root.state.navigationPage = (page - 2) % pages + 1 end,
                ui.symbol{ name = "chevron.left", size = 10, color = "#a1a1aa" } }
        end
        for index = (page - 1) * pageSize + 1, math.min(page * pageSize, #ordered) do
            local entry = ordered[index]
            local selected = entry.id == primaryEntry.id
            local icon = "square.grid.2x2"
            for _, item in ctx.data.catalog or {} do if item.widget == entry.widget then icon = item.icon; break end end
            tabs[#tabs + 1] = ui.stack{ key = entry.id, w = tabWidth, h = 28, radius = 9,
                fill = if selected then preferences.color(ctx, "highlightColor") else nil, hover = "#ffffff18",
                pressScale = 0.96, pressFill = "#ffffff30", pressAnimate = motion.feedback, help = entry.title,
                onClick = function(root) choose(root, entry.id) end,
                ui.symbol{ name = icon, size = 13, color = if selected then "#ffffff" else "#a1a1aa" } }
        end
        if pages > 1 then
            tabs[#tabs + 1] = ui.stack{ key = "next-page", w = chevron, h = 28, radius = 9, hover = "#ffffff18",
                onClick = function(root) root.state.navigationPage = page % pages + 1 end,
                ui.symbol{ name = "chevron.right", size = 10, color = "#a1a1aa" } }
        end
        local labelled = side >= 110
        panel[#panel + 1] = ui.row(tabs)
        panel[#panel + 1] = ui.stack{ key = "settings", w = if labelled then 87 else 30, h = 28, radius = 9, fill = "#ffffff16", hover = "#ffffff24",
            align = "top", dx = bandDX, dy = bandDY, appear = motion.appear, exit = motion.exit,
            pressScale = 0.94, pressAnimate = motion.feedback, onClick = openSettings, help = "Add and customize island widgets",
            ui.row{ gap = 5, ui.symbol{ name = "slider.horizontal.3", size = 12, color = "#ffffff" },
                if labelled then ui.text{ text = "Widgets", size = 11, weight = "semibold", color = "#ffffff" } else nil } }
    end
    return ui.stack(tree)
end

function trigger(ctx, event)
    if ctx.data.island and event.name == "settings" then openSettings(ctx) end
end
