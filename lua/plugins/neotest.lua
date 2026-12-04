return {
    "nvim-neotest/neotest",
    dependencies = {
        "nvim-lua/plenary.nvim",
        "nvim-treesitter/nvim-treesitter",
        "nvim-neotest/nvim-nio",
        "nvim-neotest/neotest-python",
        -- C/C++: GoogleTest / Catch2 / doctest tests registered with CTest
        -- (gtest_discover_tests & co.); debugging runs the test binary under codelldb
        "orjangj/neotest-ctest",
    },
    config = function()
        require("neotest").setup({
            -- a sound when a run finishes (lua/sounds/neotest.lua)
            consumers = { sounds = require("sounds.neotest") },
            adapters = {
                require("neotest-python")({
                    runner = "pytest",
                    -- the project's interpreter, the one the debugger and pyright use
                    -- (lua/pyenv.lua), not neotest-python's own venv search
                    python = function(root) return { require("pyenv").python(root) } end,
                    dap = { justMyCode = false, console = "integratedTerminal" },
                }),
                require("neotest-ctest").setup({ dap_adapter = "codelldb" }),
            },
        })
    end,
    -- run/debug go through lua/debugger, which builds a CMake project first
    -- (CTest only runs what is already built)
    keys = {
        { "<leader>Tr", function() require("debugger").test("nearest") end,               desc = "Test: run nearest" },
        { "<leader>Tf", function() require("debugger").test("file") end,                  desc = "Test: run file" },
        { "<leader>Td", function() require("debugger").test("nearest", { debug = true }) end, desc = "Test: debug nearest" },
        { "<leader>Ts", function() require("neotest").summary.toggle() end,            desc = "Test: toggle summary" },
        { "<leader>To", function() require("neotest").output_panel.toggle() end,       desc = "Test: toggle output" },
        { "<leader>TX", function() require("neotest").run.stop() end,                  desc = "Test: stop" },
    },
}
