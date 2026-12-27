return {
    title = "Timer",
    icon = "timer",
    views = { "compact", "peek", "expanded" },
    options = {
        idlePriority = { type = "number", title = "Priority when idle", default = 1, min = 0, max = 100, step = 1 },
        runningPriority = { type = "number", title = "Priority while running", default = 60, min = 0, max = 100, step = 1 },
        alertSeconds = { type = "number", title = "Alert seconds", default = 8, min = 2, max = 10, step = 1 },
        preset1Name = { type = "string", title = "Preset 1 name", default = "Focus" },
        preset1Minutes = { type = "number", title = "Preset 1 minutes", default = 25, min = 1, max = 180, step = 1 },
        preset1Color = { type = "string", title = "Preset 1 color", default = "#fb923c" },
        preset2Name = { type = "string", title = "Preset 2 name", default = "Break" },
        preset2Minutes = { type = "number", title = "Preset 2 minutes", default = 5, min = 1, max = 180, step = 1 },
        preset2Color = { type = "string", title = "Preset 2 color", default = "#4ade80" },
        preset3Name = { type = "string", title = "Preset 3 name", default = "Deep Work" },
        preset3Minutes = { type = "number", title = "Preset 3 minutes", default = 45, min = 1, max = 180, step = 1 },
        preset3Color = { type = "string", title = "Preset 3 color", default = "#c084fc" },
    },
}
