return {
    title = "Energy data",
    icon = "bolt.batteryblock",
    views = { "bar" },
    capabilities = { provider = true },
    provider = { command = { "provider.py" } },
}
