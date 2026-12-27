return {
    title = "Meetings",
    icon = "calendar",
    views = { "compact", "peek", "expanded" },
    options = {
        pillMinutes = { type = "number", title = "Side pill this many minutes before", default = 10, min = 1, max = 30, step = 1 },
        idlePriority = { type = "number", title = "Priority otherwise", default = 3, min = 0, max = 100, step = 1 },
        leadMinutes = { type = "number", title = "Peek this many minutes before", default = 5, min = 1, max = 30, step = 1 },
        alertSeconds = { type = "number", title = "Alert seconds", default = 6, min = 2, max = 10, step = 1 },
    },
}
