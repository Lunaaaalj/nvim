-- Tiny coroutine helpers so the launch flow (pick a target, ask for args,
-- configure CMake, build, then start the session) reads top to bottom instead
-- of as nested callbacks. Everything that waits must run inside `M.run`.

local M = {}

local function resume(co, ...)
  local ok, err = coroutine.resume(co, ...)
  if not ok then
    vim.schedule(function() vim.notify(tostring(err), vim.log.levels.ERROR, { title = "debugger" }) end)
  end
end

--- Run `fn(...)` as a coroutine; errors are reported, not raised.
function M.run(fn, ...)
  local args = vim.F.pack_len(...)
  local co = coroutine.create(function()
    local ok, err = xpcall(fn, debug.traceback, vim.F.unpack_len(args))
    if not ok then error(err, 0) end
  end)
  resume(co)
end

--- Wait for `start(cb)` to call `cb(...)` and return its arguments. The resume
--- is scheduled, so a callback that fires synchronously (some vim.ui.select
--- implementations) doesn't resume a coroutine that hasn't yielded yet.
function M.await(start)
  local co, main = coroutine.running()
  assert(co and not main, "debugger.async: await outside M.run")
  start(function(...)
    local res = vim.F.pack_len(...)
    vim.schedule(function() resume(co, vim.F.unpack_len(res)) end)
  end)
  return coroutine.yield()
end

---@return vim.SystemCompleted
function M.system(cmd, opts)
  return M.await(function(cb) vim.system(cmd, opts or {}, cb) end)
end

function M.select(items, opts)
  return M.await(function(cb) vim.ui.select(items, opts or {}, cb) end)
end

function M.input(opts)
  return M.await(function(cb) vim.ui.input(opts or {}, cb) end)
end

function M.sleep(ms)
  return M.await(function(cb) vim.defer_fn(cb, ms) end)
end

return M
