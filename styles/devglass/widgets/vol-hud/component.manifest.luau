return {
    title = "Volume & Brightness",
    icon = "speaker.wave.2.fill",
    views = { "compact", "peek", "expanded" },
    options = {
        priority = { type = "number", title = "Compact priority", default = 0, min = 0, max = 100, step = 1 },
        alertSeconds = {
            type = "number",
            title = "HUD seconds",
            default = 1.6,
            min = 1,
            max = 6,
            step = 0.2,
        },
    },
}
