-- Attaching the debugger to something already running (<leader>dA).
--
-- C/C++ (codelldb):
--   * a process of yours, picked by name/pid.
-- Python (debugpy):
--   * this file started in a terminal under debugpy, then attached: the program
--     gets a real terminal (curses, input(), colours), unlike the console.
--     debugpy is Mason's copy put on PYTHONPATH, so the project venv needs
--     nothing installed (debugpy's own launcher does the same),
--   * a debugpy already listening on host:port (`python -m debugpy --listen
--     5678 --wait-for-client app.py`, a container, a remote box),
--   * a running Python process by pid. Best effort: debugpy injects itself
--     through lldb, which macOS refuses for hardened or system interpreters.

local A = require("debugger.async")

local M = {}

local function mason_debugpy()
  local base = vim.fn.stdpath("data") .. "/mason/packages/debugpy/venv"
  local sp = vim.fn.glob(base .. "/lib/python*/site-packages", false, true)[1]
  return base .. "/bin/python", sp
end

local function free_port()
  local tcp = assert(vim.uv.new_tcp())
  tcp:bind("127.0.0.1", 0)
  local port = tcp:getsockname().port
  tcp:close()
  return port
end

-- Wait until something listens on `port` (lsof, not a test connection: a
-- debugpy waiting for its client would take that connection as the client).
local function wait_listening(port, timeout_ms)
  local deadline = vim.uv.now() + timeout_ms
  while vim.uv.now() < deadline do
    local res = A.system({ "lsof", "-nP", "-iTCP:" .. port, "-sTCP:LISTEN", "-t" }, { text = true })
    if res.code == 0 and vim.trim(res.stdout or "") ~= "" then return true end
    A.sleep(150)
  end
  return false
end

-- The project's debugpy / codelldb options (debugger.settings) go into
-- attach configs too.
local function py_attach(ctx, name, port, host)
  return vim.tbl_extend("force", require("debugger.targets").python_options(ctx), {
    type = "python",
    request = "attach",
    name = name,
    connect = { host = host or "127.0.0.1", port = port },
  })
end

local function run(cfg) vim.schedule(function() require("dap").run(cfg) end) end

local function python_file_in_terminal(ctx)
  local S = require("debugger.state")
  local proj = S.project(ctx.root)
  local args = A.input({ prompt = "Args: ", default = proj.args["attach-file"] or "" })
  if args == nil then return end
  proj.args["attach-file"] = args
  S.save("launch")
  local _, sp = mason_debugpy()
  if not sp then
    return vim.notify("debugpy isn't installed (Mason)", vim.log.levels.ERROR, { title = "debug" })
  end
  -- the project's interpreter, working directory and environment
  local Set = require("debugger.settings")
  local interp = Set.project(ctx, "python.interpreter")
  local python = interp and (interp:find("/") and Set.path(ctx, interp) or interp) or require("pyenv").python(ctx.file)
  local env = ""
  for k, v in pairs(Set.get(ctx, "debug.env") or {}) do
    env = env .. k .. "=" .. vim.fn.shellescape(tostring(v)) .. " "
  end
  local port = free_port()
  local base = vim.fs.basename(ctx.file)
  local cmd = ("%sPYTHONPATH=%s${PYTHONPATH:+:$PYTHONPATH} %s -m debugpy --listen 127.0.0.1:%d --wait-for-client %s %s")
    :format(env, vim.fn.shellescape(sp), vim.fn.shellescape(python), port, vim.fn.shellescape(ctx.file), args)
  local T = require("terminals")
  local id = T.new({ dir = Set.path(ctx, Set.get(ctx, "debug.cwd")) or ctx.root, name = "debugpy: " .. base })
  if not id then return end
  T.send({ cmd }, id)
  vim.cmd("stopinsert | wincmd p")
  if not wait_listening(port, 15000) then
    return vim.notify("debugpy didn't start listening on port " .. port, vim.log.levels.ERROR, { title = "debug" })
  end
  run(py_attach(ctx, base .. " (terminal)", port))
end

local function python_host_port(ctx)
  local S = require("debugger.state")
  local proj = S.project("attach")
  local addr = A.input({ prompt = "debugpy at host:port: ", default = proj.last_addr or "127.0.0.1:5678" })
  if not addr or addr == "" then return end
  local host, port = addr:match("^(.-):(%d+)$")
  if not port then host, port = "127.0.0.1", addr:match("^%d+$") end
  if not port then return vim.notify("Expected host:port, got " .. addr, vim.log.levels.WARN, { title = "debug" }) end
  proj.last_addr = addr
  S.save("launch")
  run(py_attach(ctx, "attach " .. addr, tonumber(port), host ~= "" and host or "127.0.0.1"))
end

local function pick_proc(filter)
  local procs = vim.tbl_filter(function(p)
    return p.pid ~= vim.fn.getpid() and (not filter or p.name:lower():find(filter, 1, true) ~= nil)
  end, require("dap.utils").get_processes())
  if #procs == 0 then
    vim.notify("No matching processes", vim.log.levels.INFO, { title = "debug" })
    return nil
  end
  local choice = A.select(procs, {
    prompt = "Attach to",
    format_item = function(p) return ("%7d  %s"):format(p.pid, p.name) end,
  })
  return choice and choice.pid
end

local function python_pid(ctx)
  local pid = pick_proc("python")
  if not pid then return end
  local mpy = mason_debugpy()
  local port = free_port()
  local res = A.system({ mpy, "-m", "debugpy", "--listen", "127.0.0.1:" .. port, "--pid", tostring(pid) }, { text = true })
  if res.code ~= 0 then
    return vim.notify("debugpy couldn't inject into " .. pid .. ":\n" .. (res.stderr or ""), vim.log.levels.ERROR,
      { title = "debug" })
  end
  if not wait_listening(port, 10000) then
    return vim.notify("Injected, but nothing listens on " .. port .. " (macOS may have blocked it)",
      vim.log.levels.ERROR, { title = "debug" })
  end
  run(py_attach(ctx, "attach pid " .. pid, port))
end

local function lldb_pid(ctx)
  local pid = pick_proc(nil)
  if not pid then return end
  run(vim.tbl_extend("force", require("debugger.targets").lldb_options(ctx),
    { type = "codelldb", request = "attach", name = "attach pid " .. pid, pid = pid }))
end

function M.pick()
  A.run(function()
    local ctx = require("debugger.targets").context()
    local items = {}
    if ctx.lang == "python" and ctx.file ~= "" then
      items[#items + 1] = { label = "Run this file in a terminal under debugpy, then attach", fn = python_file_in_terminal }
    end
    if ctx.lang ~= "cpp" then
      items[#items + 1] = { label = "Python: attach to debugpy at host:port", fn = python_host_port }
      items[#items + 1] = { label = "Python: attach to a running process (best effort)", fn = python_pid }
    end
    if ctx.lang ~= "python" then
      items[#items + 1] = { label = "C/C++: attach to a running process (codelldb)", fn = lldb_pid }
    end
    local choice = #items == 1 and items[1]
      or A.select(items, { prompt = "Attach", format_item = function(i) return i.label end })
    if choice then choice.fn(ctx) end
  end)
end

return M
