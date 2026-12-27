return {
    options = {
        date = { type = "boolean", title = "Show date", default = true },
        icon = { type = "boolean", title = "Show calendar icon", default = false },
        dateFormat = {
            type = "string",
            title = "Date format (strftime)",
            default = "%a, %b %-d",
            maxLength = 64,
        },
        timeFormat = {
            type = "string",
            title = "Time format (strftime; empty = system clock)",
            default = "",
            maxLength = 64,
        },
        formatHelp = {
            type = "boolean",
            title = "Show format reference (replaces the calendar popout)",
            default = false,
        },
    },
}
