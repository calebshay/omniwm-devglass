return {
    title = "Tailscale data",
    icon = "network",
    views = { "bar" },
    capabilities = { provider = true },
    provider = { command = { "provider.py" } },
}
