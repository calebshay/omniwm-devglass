-- Invisible key bridge. OmniWM only accepts `brightness up|down` from inside a widget, so Karabiner-Elements calls
--   omniwmctl shell trigger keys brightness up|down
-- and this hook forwards it. (Volume keys use `omniwmctl command volume-up|volume-down|volume-mute` directly.)
function render(_ctx: Context)
    return ui.box{ w = 0, h = 0 }
end

function trigger(_ctx: Context, event)
    if event.name == "brightness" and (event.value == "up" or event.value == "down") then
        omniwm.run("brightness " .. event.value)
    end
end
