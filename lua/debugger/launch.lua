-- Starting a debug session: resolve what to debug, build it, then run it.
--
--   start()              <leader>dc with no session: the target this project
--                        debugged last (else the only one, else a picker),
--                        with the args it had
--   start({ ask_args })  <leader>da: the same, asking for the arguments first
--                        (prefilled with the last ones for that target)
--   start({ pick })      <leader>dT: choose the target again
--   again()              <leader>dl / <leader>dR: rebuild and rerun the last
--                        launch (terminating a running session first)
--
-- The memory is per project root in stdpath("state")/debugger/launch.json:
-- the target per language, the args per target, the Python module. How it
-- builds and launches is the project's Debug settings (debugger.settings,
-- <leader>, → Debug).

local A = require("debugger.async")
local T = require("debugger.targets")
local S = require("debugger.state")
local Set = require("debugger.settings")

local M = {}

---@type { ctx: debugger.Ctx, entry: table, args: string }?
M.last = nil

local MORE = { id = "__more", label = "Other configurations…  (all of nvim-dap's, .vscode/launch.json)" }

-- nvim-dap's entry points run their own coroutines: call them from the main
-- loop, never from inside ours.
local function later(fn) vim.schedule(fn) end

local function stop_session()
  local dap = require("dap")
  if not dap.session() then return end
  A.await(function(cb) dap.terminate(nil, nil, cb) end)
end

local function choose(ctx, entries, pick)
  local sticky = S.project(ctx.root)[ctx.lang]
  if not pick then
    for _, e in ipairs(entries) do
      if e.id == sticky then return e end
    end
    -- nothing remembered: the project's default target, if it names one here
    local default = T.find(ctx, entries, Set.get(ctx, "debug.default_target"))
    if default then return default end
    if #entries == 1 then return entries[1] end
    -- Python: the file you're in is the obvious default
    if ctx.lang == "python" and entries[1] and entries[1].id == "file" then return entries[1] end
  end
  local items = {}
  for _, e in ipairs(entries) do
    if e.id == sticky then table.insert(items, 1, e) else items[#items + 1] = e end
  end
  items[#items + 1] = MORE
  return A.select(items, {
    prompt = "Debug",
    format_item = function(e) return (e.id == sticky and "● " or "  ") .. e.label end,
  })
end

-- Exception breakpoints for a session of `type`: the project's filters, else
-- what <leader>dE last chose for that adapter, else the adapter's defaults.
-- nvim-dap reads them from dap.defaults[type] when the session initializes.
local function exception_filters(ctx, type)
  local filters = Set.get(ctx, "debug.exception_filters")
  if not filters then filters = (S.load("launch")._exceptions or {})[type] or "default" end
  require("dap").defaults[type].exception_breakpoints = filters
end

-- Build (unless just built, or the project builds by hand and the program
-- exists), make the config, apply the project's overrides, run it.
local function launch(run)
  local entry, ctx = run.entry, run.ctx
  if entry.build and not run.fresh then
    local program = type(entry.program) == "function" and entry.program() or entry.program
    if Set.get(ctx, "debug.build_first") or not (program and vim.uv.fs_stat(program)) then
      local spec = entry.build()
      if spec and not require("debugger.build").run(spec) then return end
    end
  end
  local cfg = entry.config(require("dap.utils").splitstr(run.args or ""), { pick = run.pick, ctx = ctx })
  if not cfg then return end
  local overrides = Set.get(ctx, "debug.overrides")
  if type(overrides) == "table" and next(overrides) then
    -- a launch config of the project keeps its own values
    cfg = vim.tbl_deep_extend(entry.project and "keep" or "force", cfg, overrides)
  end
  exception_filters(ctx, cfg.type)
  M.last = { ctx = ctx, entry = entry, args = run.args }
  later(function() require("dap").run(cfg) end)
end

function M.start(opts)
  opts = opts or {}
  local dap = require("dap")
  if dap.session() and not (opts.pick or opts.ask_args) then return dap.continue() end
  A.run(function()
    stop_session()
    local ctx = T.context()
    if not ctx.lang then
      -- not in a C/C++/Python buffer (a dap-ui window, the dashboard…)
      if M.last and not opts.pick then
        local args = M.last.args
        if opts.ask_args then
          args = A.input({ prompt = "Args for " .. M.last.entry.label .. ": ", default = args })
          if args == nil then return end
        end
        return launch({ ctx = M.last.ctx, entry = M.last.entry, args = args })
      end
      return later(function() dap.continue({ new = true }) end)
    end
    local entries = T.collect(ctx, require("debugger.build").run)
    if not entries then return end -- configure/build failed, already reported
    local entry = choose(ctx, entries, opts.pick)
    if not entry then return end
    if entry == MORE then return later(function() dap.continue({ new = true }) end) end

    local proj = S.project(ctx.root)
    proj[ctx.lang] = entry.id
    local args = proj.args[entry.id] or ""
    if opts.ask_args then
      args = A.input({ prompt = "Args for " .. entry.label .. ": ", default = args })
      if args == nil then return end
      proj.args[entry.id] = args
    end
    S.save("launch")
    launch({ ctx = ctx, entry = entry, args = args, pick = opts.pick, fresh = entry.fresh })
  end)
end

--- Rebuild and rerun the last launch; the first time, start().
function M.again()
  if not M.last then return M.start() end
  A.run(function()
    stop_session()
    launch({ ctx = M.last.ctx, entry = M.last.entry, args = M.last.args })
  end)
end

return M
