-- Devglass override of the stock menu button (Apple menu, app menu): a glass disc behind the icon.
local glass = require("./glass")
local button = {}

function button.render(ctx: Context, props)
    local style = ctx.data.bar.style
    local size = math.max(16, style.height - 4)
    local icon = math.min(24, math.max(14, size - 8))
    local capsule = style.transparent and style.backgrounds
    local image = if props.logo then props.logo(icon)
        elseif props.symbol then ui.symbol{ name = props.symbol, size = icon, w = icon, h = icon, color = "foreground" }
        else ui.icon{ app = props.app, pid = props.pid, w = icon, h = icon, placeholder = "app.dashed" }
    local hit = ui.stack{ w = size, h = size, onClick = props.action, help = props.help,
        radius = if capsule then size / 2 else 4, hover = "accent/0.16", image }
    if not capsule or style.vertical then
        return hit
    end
    return ui.stack{ w = size, h = size, glass.body("menu-glass", size / 2), hit }
end

return button
