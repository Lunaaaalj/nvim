-- Graphite: the blog's greys as a scheme with no hue, developed in its own repo
-- (~/Downloads/GitHub/graphitecs.nvim; README / :help graphitecs). Matches the
-- kitty `graphite` profile and is drawn for Xanh Mono.
-- `graphitecs` follows 'background' (use it with <leader>uB);
-- `graphitecs-dark` / `graphitecs-light` are fixed.
return {
    dir = vim.fn.expand("~/Downloads/GitHub/graphitecs.nvim"),
    name = "graphitecs.nvim",
    lazy = false,
    priority = 1000,
    config = function()
        require("graphitecs").setup({
            transparent = function() return vim.g.ui_transparent end, -- <leader>ub
        })
    end,
}
