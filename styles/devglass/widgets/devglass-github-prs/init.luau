-- GitHub PRs: open-PR count in the bar, popout listing each PR (click to open).
-- Reads the devglass-github-data widget's shell vars (github_meta, github_q1..N), so it makes no GitHub calls of its own and
-- needs no token. Add the devglass-github-data item to a bar lane to feed it. Queries live in devglass-github-data/provider.py.

local look = require("../lib/look")

local PANE_WIDTH = 300 -- the checks pane beside the list
local MAX_HEIGHT = 640
local HEADER_OFFSET = 29 -- the "Pull requests" header row plus the gap under it: lines the pane up with the first card

local function age(since: number?): string?
    if not since then
        return nil
    end
    local d = os.time() - since
    if d < 90 then
        return "now"
    elseif d < 3600 then
        return string.format("%dm", d // 60)
    elseif d < 86400 then
        return string.format("%dh", d // 3600)
    elseif d < 86400 * 60 then
        return string.format("%dd", d // 86400)
    end
    return string.format("%dmo", d // (86400 * 30))
end

local function decode(raw)
    if type(raw) ~= "string" then
        return nil
    end
    local ok, value = pcall(json.decode, raw)
    return if ok and type(value) == "table" then value else nil
end

-- Build the view model from the devglass-github-data vars.
local function model(ctx: Context)
    local vars = ctx.data.vars
    local meta = decode(vars.github_meta)
    local settings = ctx.data.settings or {}
    local wanted = if type(settings.bar) == "string" then string.lower(settings.bar) else ""
    local sections = {}
    local listing = if meta and type(meta.queries) == "table" then meta.queries else {}
    for _, entry in listing do
        local q = if type(entry) == "table" and type(entry.key) == "string" then decode(vars["github_q_" .. entry.key]) else nil
        if q then
            sections[#sections + 1] = { key = entry.key, title = if type(q.title) == "string" then q.title else entry.key,
                total = if type(q.total) == "number" then q.total else 0, items = if type(q.items) == "table" then q.items else {},
                err = if type(q.err) == "string" then q.err else nil }
        end
    end
    -- The query shown in the bar: named by title or key in the `bar` setting; the first one when unset or unknown.
    local barKey = if sections[1] then sections[1].key else ""
    for _, section in sections do
        if wanted ~= "" and (string.lower(section.title) == wanted or section.key == wanted) then
            barKey = section.key
        end
    end
    local m = { sections = sections, err = meta and type(meta.err) == "string" and meta.err or nil, failed = 0, barFailed = false,
        barTitle = "Review requests", total = 0, count = nil, ts = meta and meta.ts or nil, missing = meta == nil }
    for _, section in sections do
        m.total += section.total
        if section.key == barKey then
            m.count = section.total
            m.barTitle = section.title
            m.barFailed = section.err ~= nil
        end
        if section.err then
            m.failed += 1
        end
    end
    m.stale = type(m.ts) == "number" and (os.time() - m.ts) > 600
    return m
end

-- Section card: the style's look.group (the style decides how cards look).
local function card(ctx: Context, key: string, props, index: number)
    return look.group(props)
end

function render(ctx: Context)
    local m = model(ctx)
    local problem = m.failed > 0 or m.err ~= nil or m.missing
    local props = { onClick = ui.popout }
    props[1] = look.barGlyph(ctx, { name = "arrow.triangle.pull" })
    props[2] = look.text{ text = if m.barFailed then "!" elseif m.count then tostring(m.count) else "–",
        size = 13 * look.scale(ctx), weight = "medium",
        color = if problem then "warning" elseif m.stale then "secondaryForeground" elseif (m.count or 0) > 0 then "accent" else nil }
    local help = if m.missing then "No GitHub data: add the github-data item to a bar lane"
        elseif m.err then "GitHub: " .. m.err
        elseif problem then "Some queries have problems · click for details"
        elseif m.stale then m.barTitle .. " (data is stale)" else m.barTitle .. " · click for all pull requests"
    local button = look.bar(ctx, props)
    button.onClick = ui.popout
    button.help = help
    return button
end

-- Rows open from onPress (their onClick is ui.popout, which closes the popout). A press can be delivered more than
-- once per click, so the same URL is not opened again within a second.
local lastOpened, lastOpenedAt = nil, 0

local function openPR(entry)
    return function(_ctx: Context)
        local url = string.format("https://github.com/%s/pull/%d", entry.r, entry.n)
        local now = os.clock()
        if url == lastOpened and now - lastOpenedAt < 1 then
            return
        end
        lastOpened, lastOpenedAt = url, now
        omniwm.open(url)
    end
end

-- CI rollup state -> icon, color and words.
local function ciView(state: string?)
    if state == "SUCCESS" then
        return "checkmark.circle.fill", "success", "CI passing"
    elseif state == "FAILURE" or state == "ERROR" then
        return "xmark.circle.fill", "error", "CI failing"
    elseif state == "PENDING" or state == "EXPECTED" then
        return "clock.fill", "warning", "CI running"
    end
    return "minus.circle", "secondaryForeground", "no CI status"
end

local REVIEW = { APPROVED = "approved", CHANGES_REQUESTED = "changes requested", REVIEW_REQUIRED = "needs review" }

-- Clicking a row's CI icon or check dots shows that pull request's checks in a pane beside the list; clicking
-- again (or the pane's close button) hides it, and the popout goes back to its narrow width.
local function entryKey(entry)
    return entry.r .. "#" .. tostring(entry.n)
end

local function toggleChecks(entry)
    return function(next: Context)
        local key = entryKey(entry)
        if next.state.checksKey == key then
            next.state.checksKey = nil
        else
            next.state.checksKey = key
            next.state.checksX = entry.x -- nil when the pull request has no checks
            next.state.checksTitle, next.state.checksRepo, next.state.checksNumber = entry.t, entry.r, entry.n
        end
    end
end

local function closeChecks(next: Context)
    next.state.checksKey = nil
end

local CHECK_ICONS = {
    s = { "checkmark.circle.fill", "success" }, f = { "xmark.circle.fill", "error" },
    p = { "clock.fill", "warning" }, n = { "minus.circle", "secondaryForeground" },
}

-- Right-hand pane: the checks of the selected pull request, grouped by the app that reports them.
-- Returns nil when nothing is selected (or the selection is no longer listed).
local function checksPane(ctx: Context, m)
    local key, x = ctx.state.checksKey, ctx.state.checksX
    local present = false
    for _, section in m.sections do
        for _, entry in section.items do
            present = present or (key ~= nil and entryKey(entry) == key)
        end
    end
    if not present then
        return nil
    end
    local inner = PANE_WIDTH - 24
    local rows = { w = inner, gap = 6, center = false,
        ui.row{ w = inner, gap = 6,
            look.text{ text = ctx.state.checksTitle or "", size = 13, weight = "semibold", maxWidth = inner - 30, lines = 2, grow = 1 },
            ui.stack{ w = 22, h = 22, radius = look.radius(8), hover = "accent/0.16", cursor = "pointer", onClick = closeChecks,
                help = "Close", ui.symbol{ name = "xmark", size = 11, color = "secondaryForeground" } } } }
    local lines = 2
    rows[#rows + 1] = look.text{ text = string.format("%s #%d", ctx.state.checksRepo or "", ctx.state.checksNumber or 0),
        size = 11, color = "secondaryForeground", maxWidth = inner }
    local detail = if x then decode(ctx.data.vars["github_ck_" .. x]) else nil
    if not detail or type(detail.g) ~= "table" then
        rows[#rows + 1] = look.text{ text = if x then "No check details available." else "No checks reported.", size = 11,
            color = "secondaryForeground" }
    else
        for _, group in detail.g do
            rows[#rows + 1] = look.text{ text = tostring(group[1]), size = 11, weight = "medium", color = "secondaryForeground" }
            lines += 1
            for _, check in group[2] or {} do
                local icon = CHECK_ICONS[check[2]] or CHECK_ICONS.n
                rows[#rows + 1] = ui.row{ gap = 6, w = inner,
                    ui.symbol{ name = icon[1], size = 13, color = icon[2] },
                    look.text{ text = tostring(check[1]), size = 12, maxWidth = PANE_WIDTH - 54 } }
                lines += 1
            end
        end
        if type(detail.m) == "number" and detail.m > 0 then
            rows[#rows + 1] = look.text{ text = string.format("+%d more checks not shown", detail.m), size = 11,
                color = "secondaryForeground" }
        end
    end
    local body = ui.column(rows)
    if lines * 22 + 40 > MAX_HEIGHT - 28 then
        body = ui.column{ w = inner, h = MAX_HEIGHT - 68, scroll = true, body }
    end
    return look.group({ w = PANE_WIDTH, body })
end

local DOT_COLORS = { s = "success", f = "error", p = "warning", n = "secondaryForeground" }

-- Approvals: green with at least one; a red alert icon (instead of the check) while changes are requested.
local function approvalView(entry)
    local count = entry.ap or 0
    if entry.cr then
        return "exclamationmark.circle.fill", "error", "changes requested"
    elseif count > 0 then
        return "checkmark.circle.fill", "success", string.format("%d approval%s", count, if count == 1 then "" else "s")
    end
    return "checkmark.circle", "secondaryForeground", "no approvals yet"
end

local function row(entry, width: number, selected: string?)
    local meta = entry.r .. " #" .. tostring(entry.n)
    if entry.a then
        meta ..= " · " .. entry.a
    end
    if entry.d then
        meta ..= " · draft"
    end
    local review = REVIEW[entry.rv or ""]
    local icon, color, words = ciView(entry.ci)
    local approvalIcon, approvalColor, approvalWords = approvalView(entry)
    -- Third line: approvals, lines changed, age and one dot per check.
    local stats = { gap = 8,
        ui.row{ gap = 3, ui.symbol{ name = approvalIcon, size = 11, color = approvalColor },
            look.text{ text = tostring(entry.ap or 0), size = 11, color = approvalColor } } }
    if type(entry.ad) == "number" and type(entry.de) == "number" then
        stats[#stats + 1] = look.text{ text = "+" .. tostring(entry.ad), size = 11, color = "success" }
        stats[#stats + 1] = look.text{ text = "−" .. tostring(entry.de), size = 11, color = "error" }
    end
    local since = age(entry.u)
    if since then
        stats[#stats + 1] = look.text{ text = since, size = 11, color = "secondaryForeground" }
    end
    if type(entry.ck) == "string" and entry.ck ~= "" then
        local dots = { gap = 3, pad = 2, radius = look.radius(6), hover = "accent/0.20", cursor = "pointer",
            onClick = toggleChecks(entry), help = "Show checks" }
        for index = 1, #entry.ck do
            dots[#dots + 1] = ui.symbol{ name = "circle.fill", size = 6, color = DOT_COLORS[entry.ck:sub(index, index)] or "secondaryForeground" }
        end
        stats[#stats + 1] = ui.row(dots)
    end
    return ui.row{ w = width - 24, gap = 8, pad = 4, radius = look.radius(8), hover = "accent/0.16", cursor = "pointer",
        fill = if selected ~= nil and selected == entryKey(entry) then "accent/0.10" else nil,
        onPress = openPR(entry), onClick = ui.popout, -- press opens the PR; the click is the popout's own close
        help = words .. " · " .. approvalWords .. (if review then " · " .. review else "") .. " · open on GitHub",
        ui.stack{ pad = 2, radius = look.radius(6), hover = "accent/0.20", cursor = "pointer", onClick = toggleChecks(entry),
            help = "Show checks", ui.symbol{ name = icon, size = 14, color = color } },
        ui.column{ gap = 2, center = false, grow = 1,
            look.text{ text = entry.t, size = 13, maxWidth = width - 94,
                color = if entry.d then "secondaryForeground" else nil },
            look.text{ text = meta, size = 11, color = "secondaryForeground", maxWidth = width - 94 },
            ui.row(stats) },
        ui.symbol{ name = "arrow.up.right", size = 11, color = "secondaryForeground" } }
end

function popout(ctx: Context)
    local width = math.max(look.width, 420)
    local m = model(ctx)
    local since = age(m.ts)
    local updated = if not since then "" elseif since == "now" then "updated just now" else "updated " .. since .. " ago"
    local rows = { w = width, gap = 12, center = false,
        ui.row{ w = width, gap = 8, look.text{ text = "Pull requests", size = 14, weight = "semibold", grow = 1 },
            look.text{ text = if m.ts then tostring(m.total) .. " open" else "loading…", size = 13, color = "secondaryForeground" },
            look.text{ text = updated, size = 12, color = "secondaryForeground" } } }
    if m.err then
        rows[#rows + 1] = look.text{ text = m.err, size = 11, color = "warning", maxWidth = width - 24 }
    end
    if m.missing then
        rows[#rows + 1] = look.text{ text = "No GitHub data yet. Add the github-data item to a bar lane: it runs the provider that fetches pull requests.",
            size = 11, color = "secondaryForeground", maxWidth = width - 24, lines = 3 }
    end
    local shown, sectionCount = 0, 0
    for _, section in m.sections do
        local items = section.items
        if section.err then
            sectionCount += 1
            rows[#rows + 1] = card(ctx, section.key, { w = width,
                look.text{ text = section.title, size = 11, weight = "medium", color = "warning" },
                look.text{ text = section.err, size = 11, color = "warning", maxWidth = width - 24 } }, sectionCount)
        elseif #items > 0 then
            sectionCount += 1
            shown += #items
            local failing = 0
            for _, entry in items do
                if entry.ci == "FAILURE" or entry.ci == "ERROR" then
                    failing += 1
                end
            end
            local heading = { w = width - 24, gap = 6,
                look.text{ text = section.title .. " · " .. tostring(section.total), size = 11, weight = "medium",
                    color = "secondaryForeground" } }
            if failing > 0 then
                heading[#heading + 1] = look.text{ text = string.format("%d failing", failing), size = 11,
                    weight = "medium", color = "error" }
            end
            local group = { w = width, ui.row(heading) }
            for _, entry in items do
                group[#group + 1] = row(entry, width, ctx.state.checksKey)
            end
            if section.total > #items then
                group[#group + 1] = look.text{ text = string.format("+%d more not shown", section.total - #items), size = 11,
                    color = "secondaryForeground" }
            end
            rows[#rows + 1] = card(ctx, section.key, group, sectionCount)
        end
    end
    if m.stale then
        rows[#rows + 1] = look.text{ text = "Data is stale: polling may have stopped.", size = 11, color = "warning" }
    end
    local estimate = 60 + sectionCount * 56 + shown * 62
    local list = ui.column(rows)
    if estimate > MAX_HEIGHT then
        list = ui.column{ w = width, h = MAX_HEIGHT - 28, scroll = true, list }
    end
    -- Narrow by default; the checks pane (and the extra width) only exists while a pull request's checks are open.
    local pane = checksPane(ctx, m)
    if not pane then
        return look.panel(ctx, { w = width + 28, list })
    end
    return look.panel(ctx, { w = width + 28 + 12 + PANE_WIDTH, ui.row{ gap = 12, center = false, list,
        ui.column{ center = false, ui.box{ w = 1, h = HEADER_OFFSET }, pane } } })
end
