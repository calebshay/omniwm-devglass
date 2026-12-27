return {
    options = {
        sheen = {
            type = "boolean",
            title = "Sheen overlay",
            default = true,
        },
        sheenStrength = {
            type = "number",
            title = "Sheen strength (%)",
            default = 55,
            min = 0,
            max = 100,
            step = 5,
        },
        sheenBands = {
            type = "number",
            title = "Sheen bands",
            default = 2,
            min = 1,
            max = 6,
            step = 1,
        },
        sheenAngle = {
            type = "number",
            title = "Sheen angle (degrees)",
            default = 15,
            min = -90,
            max = 90,
            step = 5,
        },
        sheenSpeed = {
            type = "number",
            title = "Sheen speed (0 = static)",
            default = 15,
            min = 0,
            max = 100,
            step = 5,
        },
    },
}
