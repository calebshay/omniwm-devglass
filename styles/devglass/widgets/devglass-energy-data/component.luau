-- Hosts provider.py (per-app energy impact from `top`, shared as the shell var energy_apps for the battery popout).
-- The bar view is intentionally empty; a component must be placed in a lane to run its provider.
return {
    views = {
        bar = function(_ctx: Context)
            return ui.box{ w = 0, h = 0 }
        end,
    },
}
