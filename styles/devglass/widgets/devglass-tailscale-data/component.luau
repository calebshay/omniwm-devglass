-- Hosts provider.py (Tailscale status from the tailscale CLI, shared as the shell var tailscale_status).
-- The bar view is intentionally empty; a component must be placed in a lane to run its provider.
return {
    views = {
        bar = function(_ctx: Context)
            return ui.box{ w = 0, h = 0 }
        end,
    },
}
