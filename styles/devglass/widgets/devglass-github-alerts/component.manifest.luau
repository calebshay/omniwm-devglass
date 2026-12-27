return {
    title = "GitHub Alerts",
    icon = "arrow.triangle.pull",
    views = { "compact", "peek", "expanded" },
    options = {
        priority = { type = "number", title = "Compact priority", default = 0, min = 0, max = 100, step = 1 },
        alertSeconds = { type = "number", title = "Alert seconds", default = 5, min = 2, max = 10, step = 1 },
    },
}
