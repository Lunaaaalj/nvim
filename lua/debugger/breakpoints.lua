-- Breakpoints that survive restarts. Every file's breakpoints (line,
-- condition, log message, hit condition) are kept in
-- stdpath("state")/debugger/breakpoints.json, keyed by absolute path.
--
--   * saved after each change made through the debugger keys, on :w (nvim-dap's
--     signs move with edits, so the shifted lines are what gets stored), and on
--     exit for unmodified buffers (a buffer left unsaved still matches the old
--     lines on disk, so its stored ones stay),
--   * restored when a file is read. That loads nvim-dap (its signs) only for
--     files that have breakpoints stored.
--
-- setup() runs at startup (lua/defaults/init.lua), before nvim-dap loads.

local S = require("debugger.state")

local M = {}

local api = vim.api

local function store() return S.load("breakpoints") end

local function file_of(buf)
  if not api.nvim_buf_is_valid(buf) or vim.bo[buf].buftype ~= "" then return nil end
  local name = api.nvim_buf_get_name(buf)
  return name ~= "" and vim.fs.normalize(name) or nil
end

--- Store `buf`'s current breakpoints (does nothing before nvim-dap loads).
function M.save(buf, write)
  buf = (buf == nil or buf == 0) and api.nvim_get_current_buf() or buf
  local file = file_of(buf)
  if not file or not package.loaded["dap.breakpoints"] then return end
  local list = {}
  for _, bp in ipairs(require("dap.breakpoints").get(buf)[buf] or {}) do
    list[#list + 1] = { line = bp.line, condition = bp.condition, logMessage = bp.logMessage, hitCondition = bp.hitCondition }
  end
  table.sort(list, function(a, b) return a.line < b.line end)
  local data = store()
  local old = data[file]
  data[file] = #list > 0 and list or nil
  if write ~= false and not vim.deep_equal(old, data[file]) then S.save("breakpoints") end
end

function M.save_all()
  if not package.loaded["dap.breakpoints"] then return end
  for _, buf in ipairs(api.nvim_list_bufs()) do
    if api.nvim_buf_is_loaded(buf) and not vim.bo[buf].modified then M.save(buf, false) end
  end
  S.save("breakpoints")
end

function M.restore(buf)
  local file = file_of(buf)
  local list = file and store()[file]
  if not list then return end
  local dap = require("dap") -- defines the signs (and runs our dap config)
  local bps = require("dap.breakpoints")
  -- already has some (re-read of a loaded buffer); get() returns { [buf] = {} }
  -- for a buffer without any
  if #(bps.get(buf)[buf] or {}) > 0 then return end
  local n = api.nvim_buf_line_count(buf)
  for _, b in ipairs(list) do
    if b.line <= n then
      bps.set({ condition = b.condition, log_message = b.logMessage, hit_condition = b.hitCondition }, buf, b.line)
    end
  end
  -- a file opened mid-session: tell the adapter too
  local session = dap.session()
  if session then session:set_breakpoints(bps.get(buf)) end
end

--- Forget every breakpoint, in loaded buffers and in the store.
function M.clear()
  local files = vim.tbl_count(store())
  local msg = ("Clear all breakpoints (stored in %d file%s)?"):format(files, files == 1 and "" or "s")
  if vim.fn.confirm(msg, "&Yes\n&No", 2) ~= 1 then return end
  if package.loaded.dap then require("dap").clear_breakpoints() end
  local data = store()
  for k in pairs(data) do data[k] = nil end
  S.save("breakpoints")
end

function M.setup()
  local group = api.nvim_create_augroup("debugger_breakpoints", { clear = true })
  api.nvim_create_autocmd("BufReadPost", {
    group = group,
    callback = function(ev)
      -- after the buffer is fully set up (and outside the autocmd, since this
      -- may load nvim-dap)
      vim.schedule(function() pcall(M.restore, ev.buf) end)
    end,
  })
  api.nvim_create_autocmd("BufWritePost", { group = group, callback = function(ev) M.save(ev.buf) end })
  api.nvim_create_autocmd("VimLeavePre", { group = group, callback = M.save_all })
end

return M
