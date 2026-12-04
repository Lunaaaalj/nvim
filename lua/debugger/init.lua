-- Debugging (nvim-dap) for C/C++ (codelldb) and Python (debugpy): the
-- actions behind the <leader>d keys (lua/plugins/dap.lua) and the setup the
-- dap spec runs once nvim-dap loads. The parts:
--
--   ui.lua           signs, colours, dap-ui layout, statusline segment
--   targets.lua      what can be debugged (CMake / Makefile / one file / Python)
--   launch.lua       pick → build → run, remembering target and args per project
--   build.lua        the build step (errors → quickfix, no stale binary)
--   breakpoints.lua  breakpoints saved across restarts
--   attach.lua       attach to a running process / debugpy
--
-- Named "debugger", not "debug": require("debug") is Lua's debug library.

local M = {}

local function dap() return require("dap") end
local function save_bps() require("debugger.breakpoints").save(0) end

local function notify(msg, level) vim.notify(msg, level or vim.log.levels.INFO, { title = "debug" }) end

-- The visual selection (charwise, joined), else the expression under the cursor.
local function current_expr()
  local mode = vim.fn.mode()
  if mode == "v" or mode == "V" or mode == "\22" then
    local lines = vim.fn.getregion(vim.fn.getpos("v"), vim.fn.getpos("."), { type = mode })
    vim.cmd("normal! \27")
    return vim.trim(table.concat(lines, "\n"))
  end
  return vim.fn.expand("<cexpr>")
end

---------------------------------------------------------------------------
-- breakpoints (each change is saved, see breakpoints.lua)

function M.toggle_breakpoint()
  dap().toggle_breakpoint()
  save_bps()
end

function M.conditional_breakpoint()
  vim.ui.input({ prompt = "Break when: " }, function(cond)
    if not cond or cond == "" then return end
    dap().set_breakpoint(cond)
    save_bps()
  end)
end

function M.log_point()
  vim.ui.input({ prompt = "Log message ({expr} is interpolated): " }, function(msg)
    if not msg or msg == "" then return end
    dap().set_breakpoint(nil, nil, msg)
    save_bps()
  end)
end

function M.clear_breakpoints() require("debugger.breakpoints").clear() end

-- Exception breakpoints: toggle the adapter's filters (Python: raised /
-- uncaught / user-unhandled; codelldb: C++ throw / catch). The choice is
-- remembered per adapter and applied to every later session.
function M.exception_breakpoints()
  local session = dap().session()
  if not session then return notify("Start a session first: the filters come from the adapter") end
  local filters = session.capabilities.exceptionBreakpointFilters or {}
  if #filters == 0 then return notify("This adapter has no exception breakpoints") end
  local S = require("debugger.state")
  local store = S.load("launch")
  store._exceptions = store._exceptions or {}
  local type = session.config.type
  local on = {}
  local remembered = store._exceptions[type]
  for _, f in ipairs(filters) do
    if remembered then
      on[f.filter] = vim.tbl_contains(remembered, f.filter)
    else
      on[f.filter] = f.default == true
    end
  end
  local A = require("debugger.async")
  A.run(function()
    while true do
      local items = {}
      for _, f in ipairs(filters) do items[#items + 1] = { f = f } end
      items[#items + 1] = { apply = true }
      local choice = A.select(items, {
        prompt = "Exception breakpoints (" .. type .. ")",
        format_item = function(i)
          if i.apply then return "Apply" end
          return (on[i.f.filter] and "[x] " or "[ ] ") .. (i.f.label or i.f.filter)
        end,
      })
      if not choice then return end
      if choice.apply then break end
      on[choice.f.filter] = not on[choice.f.filter]
    end
    local list = {}
    for _, f in ipairs(filters) do
      if on[f.filter] then list[#list + 1] = f.filter end
    end
    store._exceptions[type] = list
    S.save("launch")
    dap().defaults[type].exception_breakpoints = list
    session:set_exception_breakpoints(list)
  end)
end

---------------------------------------------------------------------------
-- sessions

function M.continue() require("debugger.launch").start() end
function M.with_args() require("debugger.launch").start({ ask_args = true }) end
function M.pick_target() require("debugger.launch").start({ pick = true }) end
function M.again() require("debugger.launch").again() end
function M.attach() require("debugger.attach").pick() end

--- Terminate the session; with none, close the UI.
function M.terminate()
  if dap().session() then dap().terminate() else require("debugger.ui").close() end
end

--- Flip justMyCode for this session (over the project's python.just_my_code).
function M.toggle_just_my_code()
  local T = require("debugger.targets")
  local ctx = T.context()
  local L = package.loaded["debugger.launch"]
  if not ctx.lang and L and L.last then ctx = L.last.ctx end
  vim.g.debug_just_my_code = not T.just_my_code(ctx)
  notify("Python: " .. (vim.g.debug_just_my_code and "only your code (justMyCode)" or "all code, libraries included")
    .. ", from the next launch, for this session")
end

--- Run (or debug) tests through neotest. C/C++ tests come from CTest, which
--- runs what is already built, so a CMake project is built first.
---@param what? "nearest"|"file"
function M.test(what, opts)
  opts = opts or {}
  local A = require("debugger.async")
  A.run(function()
    local T = require("debugger.targets")
    local ctx = T.context()
    if ctx.lang == "cpp" then
      local spec = T.cmake_build_all(ctx)
      if spec and not require("debugger.build").run(spec) then return end
    end
    vim.schedule(function()
      local args = { strategy = opts.debug and "dap" or nil }
      if what == "file" then args[1] = vim.fn.expand("%:p") end
      require("neotest").run.run(args)
    end)
  end)
end

---------------------------------------------------------------------------
-- inspecting

function M.eval() require("dapui").eval(nil, { enter = false }) end

function M.watch()
  local expr = current_expr()
  if expr == "" then return end
  require("dapui").elements.watches.add(expr)
  if not require("debugger.ui").is_open() then require("debugger.ui").open() end
end

--- The REPL: focus dap-ui's REPL window, else open it as a float.
function M.repl()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "dap-repl" then
      vim.api.nvim_set_current_win(win)
      return vim.cmd("startinsert")
    end
  end
  require("dapui").float_element("repl", { enter = true, width = math.floor(vim.o.columns * 0.6), height = 16 })
end

---------------------------------------------------------------------------

function M.setup()
  require("debugger.ui").setup()
  -- exception filters chosen in earlier sessions
  local store = require("debugger.state").load("launch")
  for type, list in pairs(store._exceptions or {}) do
    dap().defaults[type].exception_breakpoints = list
  end
end

return M
