return {
    title = "Music",
    icon = "music.note",
    views = { "compact", "peek", "expanded" },
    options = {
        playingPriority = { type = "number", title = "Priority when playing", default = 50, min = 0, max = 100, step = 1 },
        pausedPriority = { type = "number", title = "Priority when paused", default = 2, min = 0, max = 100, step = 1 },
    },
}
