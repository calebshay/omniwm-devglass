return {
    title = "Agents",
    icon = "terminal.fill",
    views = { "compact", "peek", "expanded" },
    capabilities = {
        network = { "127.0.0.1" },
        purpose = "Asks the island-data helper on localhost to open an agent in Herdr when its row is clicked.",
    },
    options = {
        waitingPriority = { type = "number", title = "Priority when waiting on you", default = 100, min = 0, max = 100, step = 1 },
        workingPriority = { type = "number", title = "Priority when working", default = 10, min = 0, max = 100, step = 1 },
        idlePriority = { type = "number", title = "Priority when idle", default = 0, min = 0, max = 100, step = 1 },
        alertSeconds = { type = "number", title = "Alert seconds", default = 4, min = 2, max = 10, step = 1 },
    },
}
