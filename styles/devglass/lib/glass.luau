-- Shared liquid-glass body: native blur, tint, rim light and shadow behind a rounded rectangle.
local glass = {}

function glass.body(key: string?, radius: number)
    return ui.glass{ key = key, blend = 10, blurRadius = 10, saturation = 1.5, fill = "foreground/0.07",
        shadowRadius = 4, ui.shape{ key = if key then key .. "-shape" else nil, radius = radius } }
end

-- A brighter, raised bubble for the active item (used over the focused workspace).
function glass.bubble(key: string, radius: number)
    return ui.glass{ key = key, blend = 8, blurRadius = 6, saturation = 1.8, fill = "foreground/0.16",
        shadowRadius = 6, shadowOffset = { x = 0, y = 2 },
        appear = { opacity = 0, scale = 0.8 }, exit = { opacity = 0, scale = 0.8 },
        ui.shape{ key = key .. "-shape", radius = radius } }
end

return glass
