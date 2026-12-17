-- How a debug session looks (layout A of the "Debug Deck" mockup,
-- https://claude.ai/artifact/4QUawmsybY5uvnqRwzVWyx):
--
--   * gutter signs ● breakpoint, ◆ conditional, ◇ log point, ✕ rejected,
--     ▶ stopped (BMP escapes: literal private-use glyphs get stripped), and the
--     stopped line as a band of the accent blended into the background,
--   * dap-ui with Scopes / Stacks / Breakpoints / Watches in a column on the
--     right (neo-tree keeps the left) and REPL + Console along the bottom; the
--     REPL's winbar carries the controls, the other elements get a title,
--   * values inline at the end of the line (nvim-dap-virtual-text),
--   * a lualine segment: `▶ <config> · paused: breakpoint` / `· running`,
--     then `■ <config> · exited 0` until the next session or the UI closes.
-- Whether the UI opens/closes with the session is the project's choice
-- (debug.open_ui / debug.close_on_exit in debugger.settings).
-- Every colour comes from the scheme through defaults/colors.lua and is rebuilt
-- on ColorScheme.

local M = {}

-- Whether the UI opens with a session and closes when it ends are project
-- settings (debug.open_ui / debug.close_on_exit, <leader>, → Debug).
M.config = {
  width = 50, -- right column; lua/layout clamps it so the editor keeps its width
  height = 10, -- bottom row
}

M.glyphs = {
  breakpoint = "\u{25CF}", -- ●
  condition = "\u{25C6}", -- ◆
  log = "\u{25C7}", -- ◇
  rejected = "\u{2715}", -- ✕
  stopped = "\u{25B6}", -- ▶
}

local api = vim.api

-- dap-ui elements' filetypes → the title their window shows
local TITLES = {
  dapui_scopes = "Scopes",
  dapui_stacks = "Stacks",
  dapui_breakpoints = "Breakpoints",
  dapui_watches = "Watches",
  dapui_console = "Console",
}

function M.highlights()
  local c = require("defaults.colors")
  local set = api.nvim_set_hl
  local acc, bg = c.accent(), c.bg()
  local fg = c.fg("Normal")
  local muted = c.fg("Comment")
  local red = c.fg("DiagnosticError", "ErrorMsg")
  local yellow = c.fg("DiagnosticWarn", "WarningMsg")
  local blue = c.fg("DiagnosticInfo", "Identifier")
  local green = c.fg("DiagnosticOk", "String")

  set(0, "DebugBreakpoint", { fg = red })
  set(0, "DebugCondition", { fg = yellow })
  set(0, "DebugLogPoint", { fg = blue })
  set(0, "DebugRejected", { fg = muted })
  set(0, "DebugStopped", { fg = acc, bold = true })
  set(0, "DebugStoppedLine", { bg = c.blend(acc, bg, 0.18) })
  set(0, "DebugTitle", { fg = acc, bold = true })
  set(0, "DebugStatus", { fg = acc, bold = true })
  set(0, "DebugStatusDone", { fg = muted })

  -- inline values: quiet, changed ones in the accent
  set(0, "NvimDapVirtualText", { fg = c.blend(blue or fg, bg, 0.8), italic = true })
  set(0, "NvimDapVirtualTextChanged", { fg = acc, italic = true, bold = true })
  set(0, "NvimDapVirtualTextError", { fg = red, italic = true })
  set(0, "NvimDapVirtualTextInfo", { fg = blue, italic = true })

  -- dap-ui (its groups are `default` links; these replace them)
  set(0, "DapUIScope", { fg = acc, bold = true })
  set(0, "DapUIType", { fg = c.fg("Type", "Normal") })
  set(0, "DapUIVariable", { fg = fg })
  set(0, "DapUIValue", { fg = fg })
  set(0, "DapUIModifiedValue", { fg = acc, bold = true })
  set(0, "DapUIDecoration", { fg = muted })
  set(0, "DapUIThread", { fg = fg, bold = true })
  set(0, "DapUIStoppedThread", { fg = acc, bold = true })
  set(0, "DapUIFrameName", { fg = fg })
  set(0, "DapUICurrentFrameName", { fg = acc, bold = true })
  set(0, "DapUISource", { fg = muted })
  set(0, "DapUILineNumber", { fg = muted })
  set(0, "DapUIBreakpointsPath", { fg = fg, bold = true })
  set(0, "DapUIBreakpointsInfo", { fg = blue })
  set(0, "DapUIBreakpointsCurrentLine", { fg = acc, bold = true })
  set(0, "DapUIBreakpointsLine", { fg = muted })
  set(0, "DapUIBreakpointsDisabledLine", { fg = muted, italic = true })
  set(0, "DapUIWatchesEmpty", { fg = muted, italic = true })
  set(0, "DapUIWatchesValue", { fg = fg })
  set(0, "DapUIWatchesError", { fg = red })
  set(0, "DapUIFloatBorder", { fg = c.fg("FloatBorder", "Comment") })
  set(0, "DapUIWinSelect", { fg = acc, bold = true })
  set(0, "DapUIPlayPause", { fg = green })
  set(0, "DapUIRestart", { fg = acc })
  set(0, "DapUIStop", { fg = red })
  for _, g in ipairs({ "DapUIStepOver", "DapUIStepInto", "DapUIStepBack", "DapUIStepOut" }) do
    set(0, g, { fg = fg })
  end
  set(0, "DapUIUnavailable", { fg = muted })
  -- the controls sit in the REPL's winbar: same groups when it isn't current
  for _, g in ipairs({ "PlayPause", "Restart", "Stop", "StepOver", "StepInto", "StepBack", "StepOut", "Unavailable" }) do
    set(0, "DapUI" .. g .. "NC", { link = "DapUI" .. g })
  end
end

local function signs()
  local g = M.glyphs
  local define = vim.fn.sign_define
  define("DapBreakpoint", { text = g.breakpoint, texthl = "DebugBreakpoint" })
  define("DapBreakpointCondition", { text = g.condition, texthl = "DebugCondition" })
  define("DapLogPoint", { text = g.log, texthl = "DebugLogPoint" })
  define("DapBreakpointRejected", { text = g.rejected, texthl = "DebugRejected" })
  define("DapStopped", { text = g.stopped, texthl = "DebugStopped", linehl = "DebugStoppedLine", numhl = "DebugStopped" })
end

-- Titles on the elements' windows, and floats drawn solid (the global
-- 'winblend' tints them).
local function decorate(win)
  if not api.nvim_win_is_valid(win) then return end
  local buf = api.nvim_win_get_buf(win)
  local ft = vim.bo[buf].filetype
  if api.nvim_win_get_config(win).relative ~= "" then
    if ft:match("^dapui_") or ft == "dap-repl" then vim.wo[win].winblend = 0 end
    return
  end
  local title = TITLES[ft]
  if title then vim.wo[win].winbar = "%#DebugTitle# " .. title end
end

function M.decorate_all()
  for _, win in ipairs(api.nvim_list_wins()) do decorate(win) end
end

local stop_reason ---@type string?
M.ended = nil ---@type { name: string, text: string }?

local function refresh()
  if package.loaded.lualine then pcall(require("lualine").refresh, { place = { "statusline" } }) end
end

function M.is_open()
  for _, win in ipairs(api.nvim_list_wins()) do
    local ft = vim.bo[api.nvim_win_get_buf(win)].filetype
    if ft:match("^dapui_") or ft == "dap-repl" then return true end
  end
  return false
end

function M.open() require("dapui").open({ reset = true }) end
function M.close()
  require("dapui").close()
  M.ended = nil -- the statusline forgets the finished session with its UI
  refresh()
end
function M.toggle()
  if M.is_open() then M.close() else M.open() end
end

-- Sessions (persistence.nvim): dap-ui's windows are scratch buffers a session
-- file can't restore, so the UI is closed while the session is written and
-- comes back afterwards unless Neovim is exiting.
local reopen = false
function M.session_save_pre()
  reopen = M.is_open()
  if reopen then require("dapui").close() end
end
function M.session_save_post()
  local exiting = vim.v.exiting ~= nil and vim.v.exiting ~= vim.NIL
  if reopen and not exiting then M.open() end
  reopen = false
end

---------------------------------------------------------------------------
-- statusline

function M.status()
  local dap = package.loaded.dap
  if not dap then return "" end
  local s = dap.session()
  if s then
    local state = s.stopped_thread_id and ("paused" .. (stop_reason and ": " .. stop_reason or "")) or "running"
    return M.glyphs.stopped .. " " .. (s.config.name or "debug") .. " · " .. state
  end
  if M.ended then return "\u{25A0} " .. M.ended.name .. " · " .. M.ended.text end
  return ""
end

function M.status_hl()
  return (package.loaded.dap and require("dap").session()) and "DebugStatus" or "DebugStatusDone"
end

---------------------------------------------------------------------------

-- A setting for the session that is starting/ending: the project of the
-- launch this module started, else of the current buffer (neotest, attach
-- from nvim-dap's own picker).
local function setting(key)
  local L = package.loaded["debugger.launch"]
  local ctx = require("debugger.targets").context()
  if not ctx.lang and L and L.last then ctx = L.last.ctx end
  return require("debugger.settings").get(ctx, key)
end

function M.setup()
  local dap, dapui = require("dap"), require("dapui")
  signs()
  M.highlights()

  require("nvim-dap-virtual-text").setup({
    virt_text_pos = "eol",
    highlight_changed_variables = true,
    only_first_definition = true,
    all_references = false,
    clear_on_continue = false,
  })

  dapui.setup({
    icons = { expanded = "\u{25BE}", collapsed = "\u{25B8}", current_frame = M.glyphs.stopped },
    layouts = {
      -- listed first so it spans the full height; the bottom row then runs
      -- under everything
      {
        position = "right",
        size = M.config.width,
        elements = {
          { id = "scopes", size = 0.35 },
          { id = "stacks", size = 0.2 },
          { id = "breakpoints", size = 0.25 },
          { id = "watches", size = 0.2 },
        },
      },
      {
        position = "bottom",
        size = M.config.height,
        elements = { { id = "repl", size = 0.55 }, { id = "console", size = 0.45 } },
      },
    },
    controls = {
      enabled = true,
      element = "repl",
      icons = {
        play = "\u{25B6}", -- ▶
        pause = "\u{2016}", -- ‖
        step_into = "\u{2193}", -- ↓
        step_over = "\u{21B7}", -- ↷
        step_out = "\u{2191}", -- ↑
        step_back = "\u{21B6}", -- ↶
        run_last = "\u{21BB}", -- ↻
        terminate = "\u{25A0}", -- ■
        disconnect = "\u{2715}", -- ✕
      },
    },
    floating = { border = "rounded", mappings = { close = { "q", "<Esc>" } } },
    render = { max_type_length = 40, indent = 1 },
  })

  local group = api.nvim_create_augroup("debugger_ui", { clear = true })
  api.nvim_create_autocmd("ColorScheme", {
    group = group,
    callback = function() vim.schedule(M.highlights) end,
  })
  api.nvim_create_autocmd("BufWinEnter", {
    group = group,
    callback = function(ev)
      local ft = vim.bo[ev.buf].filetype
      if ft:match("^dapui_") or ft == "dap-repl" then
        vim.schedule(function()
          for _, win in ipairs(vim.fn.win_findbuf(ev.buf)) do decorate(win) end
        end)
      end
    end,
  })

  -- the session drives the UI and the statusline
  local after, before = dap.listeners.after, dap.listeners.before
  after.event_initialized.debugger = function()
    M.ended, stop_reason = nil, nil
    if setting("debug.open_ui") and not M.is_open() then M.open() end
    vim.schedule(M.decorate_all)
    refresh()
  end
  after.event_stopped.debugger = function(_, body)
    stop_reason = body and body.reason or nil
    refresh()
  end
  after.event_continued.debugger = function()
    stop_reason = nil
    refresh()
  end
  after.event_exited.debugger = function(session, body)
    M.ended = { name = session.config.name or "debug", text = "exited " .. tostring(body and body.exitCode or 0) }
    refresh()
  end
  before.event_terminated.debugger = function(session)
    if not M.ended then M.ended = { name = session.config.name or "debug", text = "stopped" } end
    if setting("debug.close_on_exit") then M.close() end
    vim.schedule(refresh)
  end
  -- a session that dies before it starts doesn't fire `terminated`
  before.disconnect.debugger = function() vim.schedule(refresh) end
end

return M
