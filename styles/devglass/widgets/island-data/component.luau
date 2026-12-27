-- Hosts provider.py (PR/CI alerts via gh, agent status via Herdr). The bar view is intentionally empty;
-- a component must be placed in a lane to run its provider.
return {
    views = {
        bar = function(_ctx: Context)
            return ui.box{ w = 0, h = 0 }
        end,
    },
}
