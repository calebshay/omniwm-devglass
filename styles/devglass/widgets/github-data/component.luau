-- Hosts provider.py (pull-request data from GitHub through the gh CLI, shared as shell vars).
-- Any widget can read it from ctx.data.vars: github_meta, github_q1..github_qN (pull request lists) and github_alerts
-- (new-review / CI-failure events). See provider.py for the shapes.
-- The bar view is intentionally empty; a component must be placed in a lane to run its provider.
return {
    views = {
        bar = function(_ctx: Context)
            return ui.box{ w = 0, h = 0 }
        end,
    },
}
