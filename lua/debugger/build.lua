-- Build before debugging. A spec is `{ cmd = argv | "shell string", cwd, env?,
-- label, save? }`. Runs asynchronously (inside debugger.async.run), saves
-- modified buffers first (unless `save == false`: the project's
-- debug.save_before_build), and on failure puts the compiler output in the quickfix list
-- (gcc/clang errorformat, with make's "Entering directory" handled) and opens
-- it instead of starting a session on a stale binary.

local A = require("debugger.async")

local M = {}

---@param spec { cmd: string|string[], cwd?: string, env?: table, label?: string, mkdir?: string, up_to_date?: fun(): boolean, save?: boolean }
---@return boolean ok
function M.run(spec)
  if spec.save ~= false then vim.cmd("silent! wall") end
  if spec.up_to_date and spec.up_to_date() then return true end
  if spec.mkdir then vim.fn.mkdir(spec.mkdir, "p") end
  local cmd = type(spec.cmd) == "string" and { "sh", "-c", spec.cmd } or spec.cmd
  local label = spec.label or (type(spec.cmd) == "string" and spec.cmd or table.concat(spec.cmd, " "))
  local started = vim.uv.hrtime()
  -- only announce builds that take a moment; a no-op make shouldn't flash a toast
  local announce = vim.defer_fn(function()
    vim.notify("Building " .. label .. " …", vim.log.levels.INFO, { title = "debug" })
  end, 600)
  local ok, res = pcall(A.system, cmd, { cwd = spec.cwd, env = spec.env, text = true })
  if announce and not announce:is_closing() then announce:stop(); announce:close() end
  if not ok then
    vim.notify("Can't run " .. label .. ": " .. tostring(res), vim.log.levels.ERROR, { title = "debug" })
    return false
  end
  if res.code == 0 then return true end
  local out = (res.stdout or "") .. (res.stderr or "")
  local lines = vim.split(out, "\n", { trimempty = true })
  -- relative paths in the output are relative to the build's directory
  table.insert(lines, 1, ("make: Entering directory '%s'"):format(spec.cwd or vim.fn.getcwd()))
  vim.fn.setqflist({}, " ", {
    title = "Build: " .. label,
    lines = lines,
    efm = vim.go.errorformat, -- the default knows gcc/clang and make's directories
  })
  local errors = #vim.tbl_filter(function(e) return e.valid == 1 end, vim.fn.getqflist())
  vim.cmd("botright copen")
  vim.cmd("wincmd p")
  vim.notify(("Build failed (%s, %.1fs): %d location%s in quickfix"):format(
    label, (vim.uv.hrtime() - started) / 1e9, errors, errors == 1 and "" or "s"),
    vim.log.levels.ERROR, { title = "debug" })
  return false
end

return M
