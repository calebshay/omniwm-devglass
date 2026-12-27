-- Hosts provider.py: reveals a scratchpad slot when a matching window (the Meet picture-in-picture) joins it.
-- The bar view is intentionally empty; a component must be placed in a lane to run its provider.
return {
    views = {
        bar = function(_ctx: Context)
            return ui.box{ w = 0, h = 0 }
        end,
    },
}
