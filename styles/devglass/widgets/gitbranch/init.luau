-- Git branch of the focused Ghostty terminal: branch name, uncommitted-changes dot, ahead/behind.
-- Data comes from the git-data component's provider.py (shell var git_state). Hidden outside a git repo;
-- dimmed while Ghostty is not the frontmost app.

local look = require("../lib/look")

local MAX_NAME = 28

local function decode(raw)
    if type(raw) ~= "string" then
        return nil
    end
    local value = json.decode(raw)
    return if type(value) == "table" then value else nil
end

local function clip(text: string): string
    if utf8.len(text) and utf8.len(text) > MAX_NAME then
        return string.sub(text, 1, utf8.offset(text, MAX_NAME - 1) - 1) .. "…"
    end
    return text
end

function render(ctx: Context)
    local s = decode(ctx.data.vars.git_state)
    if not s then
        return ui.box{ w = 0, h = 0 }
    end
    local scale = look.scale(ctx)
    local live = s.live == true
    if type(s.err) == "string" then
        local props = {}
        props[1] = look.barGlyph(ctx, { name = "exclamationmark.triangle", color = "warning" })
        local button = look.bar(ctx, props)
        button.help = s.err
        return button
    end
    if type(s.b) ~= "string" then
        return ui.box{ w = 0, h = 0 }
    end
    local dirty = type(s.d) == "number" and s.d or 0
    local ahead = type(s.a) == "number" and s.a or 0
    local behind = type(s.n) == "number" and s.n or 0
    local props = { gap = 5 * scale, opacity = if live then nil else 0.55 }
    props[1] = look.barGlyph(ctx, { name = "arrow.triangle.branch", color = if live then "accent" else "secondaryForeground" })
    props[2] = look.text{ text = clip(s.b), size = 12 * scale, weight = "medium", maxWidth = 260 }
    if dirty > 0 then
        props[#props + 1] = ui.box{ w = 6 * scale, h = 6 * scale, radius = 3 * scale, fill = "warning" }
    end
    if ahead > 0 or behind > 0 then
        local text = (if ahead > 0 then "↑" .. tostring(ahead) else "") .. (if behind > 0 then (if ahead > 0 then " " else "") .. "↓" .. tostring(behind) else "")
        props[#props + 1] = look.text{ text = text, size = 11 * scale, color = "secondaryForeground" }
    end
    local button = look.bar(ctx, props)
    local help = s.b
    if type(s.r) == "string" then
        help = s.r .. " · " .. help
    end
    if type(s.p) == "string" then
        help = help .. "\n" .. s.p
    end
    local status = {}
    if dirty > 0 then
        status[#status + 1] = tostring(dirty) .. " changed"
    end
    if ahead > 0 then
        status[#status + 1] = tostring(ahead) .. " ahead"
    end
    if behind > 0 then
        status[#status + 1] = tostring(behind) .. " behind"
    end
    if #status == 0 and s.d ~= nil then
        status[1] = "clean"
    end
    if #status > 0 then
        help = help .. "\n" .. table.concat(status, ", ")
    end
    if not live then
        help = help .. "\n(Ghostty is not focused)"
    end
    button.help = help
    return button
end
