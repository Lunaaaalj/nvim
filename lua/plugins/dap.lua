-- nvim-dap for C/C++ (codelldb) and Python (debugpy). This spec holds the
-- adapters and the keys; everything else (launch flow, look, persistent
-- breakpoints, attach) is lua/debugger/. Breakpoints restore at startup
-- without this spec (debugger.breakpoints is set up from defaults/init.lua and
-- loads nvim-dap only for files that have some).
local function d(name, ...)
  local args = { ... }
  return function() require("debugger")[name](unpack(args)) end
end
local function dap(name)
  return function() require("dap")[name]() end
end

return {
  {
    "mfussenegger/nvim-dap",
    dependencies = {
      "rcarriga/nvim-dap-ui",
      "nvim-neotest/nvim-nio",
      "mfussenegger/nvim-dap-python",
      "theHamsta/nvim-dap-virtual-text",
    },
    cmd = { "DapContinue", "DapToggleBreakpoint" },
    keys = {
      -- start / stop
      { "<leader>dc", d("continue"),            desc = "Debug: continue / start (last target, its args)" },
      { "<leader>da", d("with_args"),           desc = "Debug: start with arguments…" },
      { "<leader>dT", d("pick_target"),         desc = "Debug: choose what to debug…" },
      { "<leader>dl", d("again"),               desc = "Debug: rebuild + run last" },
      { "<leader>dR", d("again"),               desc = "Debug: restart (rebuild)" },
      { "<leader>dA", d("attach"),              desc = "Debug: attach to a process / debugpy…" },
      { "<leader>dx", d("terminate"),           desc = "Debug: terminate (no session: close UI)" },
      { "<leader>dp", dap("pause"),             desc = "Debug: pause" },
      -- stepping
      { "<leader>dn", dap("step_over"),         desc = "Debug: step over (next)" },
      { "<leader>di", dap("step_into"),         desc = "Debug: step into" },
      { "<leader>de", dap("step_out"),          desc = "Debug: step out (exit)" },
      { "<leader>dC", dap("run_to_cursor"),     desc = "Debug: run to cursor" },
      { "<leader>dk", dap("up"),                desc = "Debug: frame up (caller)" },
      { "<leader>dj", dap("down"),              desc = "Debug: frame down (callee)" },
      -- breakpoints
      { "<leader>db", d("toggle_breakpoint"),   desc = "Debug: toggle breakpoint" },
      { "<leader>dB", d("conditional_breakpoint"), desc = "Debug: conditional breakpoint…" },
      { "<leader>dL", d("log_point"),           desc = "Debug: log point…" },
      { "<leader>dX", d("clear_breakpoints"),   desc = "Debug: clear all breakpoints" },
      { "<leader>dE", d("exception_breakpoints"), desc = "Debug: exception breakpoints…" },
      -- inspecting
      { "<leader>dh", d("eval"),                desc = "Debug: evaluate expression", mode = { "n", "v" } },
      { "<leader>dw", d("watch"),               desc = "Debug: add to watches",      mode = { "n", "v" } },
      { "<leader>dr", d("repl"),                desc = "Debug: REPL" },
      { "<leader>du", function() require("debugger.ui").toggle() end, desc = "Debug: toggle UI" },
      { "<leader>dJ", d("toggle_just_my_code"), desc = "Debug: Python justMyCode on/off" },
    },
    config = function()
      local dap = require("dap")

      -- Python: the adapter runs on Mason's debugpy venv (mason-tool-installer);
      -- the program being debugged runs on the project's interpreter
      -- (lua/pyenv.lua), so its packages import.
      local dap_python = require("dap-python")
      dap_python.setup(vim.fn.stdpath("data") .. "/mason/packages/debugpy/venv/bin/python")
      dap_python.resolve_python = function() return require("pyenv").python() end

      -- C/C++ via codelldb (installed by mason-tool-installer).
      dap.adapters.codelldb = {
        type = "server",
        port = "${port}",
        executable = {
          command = vim.fn.stdpath("data") .. "/mason/bin/codelldb",
          args = { "--port", "${port}" },
        },
      }
      -- Reached through "Other configurations…" in the <leader>dc picker; the
      -- usual way is a target from lua/debugger/targets.lua.
      dap.configurations.cpp = {
        {
          name = "Launch an executable… (codelldb)",
          type = "codelldb",
          request = "launch",
          program = function()
            return vim.fn.input("Path to executable: ", vim.fn.getcwd() .. "/", "file")
          end,
          args = function() return require("dap.utils").splitstr(vim.fn.input("Args: ")) end,
          cwd = "${workspaceFolder}",
          stopOnEntry = false,
          terminal = "integrated",
        },
      }
      dap.configurations.c = dap.configurations.cpp
      -- the project's launch configs (projectrc.nvim) go first
      require("projectrc").dap_sync()

      -- signs, colours, dap-ui layout, statusline, remembered exception filters
      require("debugger").setup()

      -- sound cues: a stop other than a step (breakpoint, exception, pause) needs
      -- you; the program's exit code is the result
      dap.listeners.after.event_stopped["sounds"] = function(_, body)
        if body and body.reason ~= "step" then require("sounds").emit("debug", "breakpoint") end
      end
      dap.listeners.after.event_exited["sounds"] = function(_, body)
        require("sounds").emit("debug", (body and body.exitCode or 0) == 0 and "ok" or "fail")
      end
    end,
  },
}
