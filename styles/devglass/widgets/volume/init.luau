-- Devglass volume: icon only (the speaker glyph already shows mute/level); the percentage is in the tooltip.
-- Click opens the audio popout, scrolling changes the volume (as in the stock widget).

local look = require("../lib/look")
local l10n = require("../lib/l10n")
local audio = require("../lib/audio")

function render(ctx)
    local m = audio.state(ctx)
    local help = if m.muted then "Volume: muted" elseif m.percent then "Volume " .. m.percent else l10n("Volume")
    local scale = look.scale(ctx)
    local props = { onClick = ui.popout, onScroll = audio.scroll, help = help }
    props[1] = look.barGlyph(ctx, { name = m.symbol, size = 14 * scale })
    local button = look.bar(ctx, props)
    button.onClick, button.onScroll, button.help = ui.popout, audio.scroll, help
    return button
end

function popout(ctx)
    local m = audio.model(ctx)
    return look.audioPanel and look.audioPanel(ctx, m)
        or look.panel(ctx, { w = look.width + 28, audio.content(ctx, nil, m) })
end
