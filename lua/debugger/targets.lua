-- What can be debugged from the current buffer. `collect(ctx, build)` returns
-- a list of entries, each
--   { id, label, build?: fun(): spec, program?: string|fun(): string,
--     project?: true, config = function(args, opts) -> dap config }
-- (ids are what the launch memory stores; `config` may wait on prompts;
-- `build` is a function so a rerun picks up changed settings):
--
--   * the project's launch configs from projectrc.nvim (.nvim/settings.json),
--   * C/C++: the executables of a CMake project (CMake File API, configured
--     into the build dir when there is none yet), else of a Makefile or
--     projectrc build command project (built first, then found by scanning
--     for Mach-O/ELF executables), plus "this file" compiled alone with -g,
--   * Python: this file, pytest on this file (test files), a module (-m).
--
-- Every knob (build dir and type, cmake/make arguments, compiler and flags,
-- cwd, env, console, codelldb and debugpy options…) is a project setting,
-- read through debugger.settings. Runs inside debugger.async.run; `build` is
-- debugger.build.run.

local A = require("debugger.async")
local Set = require("debugger.settings")

local M = {}

-- where an existing CMake build tree is looked for (first with a CMakeCache.txt)
M.build_dirs = { "build", "build/debug", "build/Debug", "cmake-build-debug", "out/build/debug" }

local uv = vim.uv
local function stat(p) return p and uv.fs_stat(p) end
local function mtime(p)
  local s = stat(p)
  return s and (s.mtime.sec + s.mtime.nsec / 1e9) or 0
end
local function read_json(p)
  local f = p and io.open(p, "r")
  if not f then return nil end
  local ok, v = pcall(vim.json.decode, f:read("*a"))
  f:close()
  return ok and v or nil
end
local function within(root, p) return p == root or p:sub(1, #root + 1) == root .. "/" end
local function rel(root, p) return within(root, p) and p:sub(#root + 2) or vim.fn.fnamemodify(p, ":~") end
local function touch(p)
  vim.fn.mkdir(vim.fs.dirname(p), "p")
  local f = io.open(p, "a")
  if f then f:close() end
end
local function file_of(ctx) return ctx.file or ctx.path or "" end
local function nonempty(t) return (type(t) == "table" and next(t) ~= nil) and t or nil end
local function strings(t)
  if type(t) ~= "table" or next(t) == nil then return nil end
  local out = {}
  for k, v in pairs(t) do out[k] = tostring(v) end
  return out
end

local CFAMILY = { c = true, cpp = true, objc = true, objcpp = true, cuda = true, cmake = true, make = true }
local SOURCE = { c = "c", m = "c", cc = "cpp", cpp = "cpp", cxx = "cpp", ["c++"] = "cpp", mm = "cpp" }

---@class debugger.Ctx
---@field buf integer
---@field file string  absolute path of a file buffer, else ""
---@field ft string
---@field lang? "cpp"|"python"
---@field root string

---@return debugger.Ctx
function M.context(buf)
  buf = buf or vim.api.nvim_get_current_buf()
  local name = vim.api.nvim_buf_get_name(buf)
  local file = (vim.bo[buf].buftype == "" and name ~= "") and vim.fs.normalize(name) or ""
  local ft = vim.bo[buf].filetype
  local lang = ft == "python" and "python" or (CFAMILY[ft] and "cpp") or nil
  local ok, prc = pcall(require, "projectrc")
  local root = ok and prc.root(buf) or vim.fn.getcwd()
  return { buf = buf, file = file, ft = ft, lang = lang, root = vim.fs.normalize(root) }
end

-- A build spec with the project's "save first" choice.
local function spec(ctx, s)
  s.save = Set.get(ctx, "debug.save_before_build")
  return s
end

---------------------------------------------------------------------------
-- C/C++

local function console(ctx) return Set.get(ctx, "debug.console") == "console" end

--- codelldb options shared by launch and attach configs.
function M.lldb_options(ctx)
  local map
  for from, to in pairs(Set.get(ctx, "lldb.source_map") or {}) do
    map = map or {}
    map[from] = Set.path(ctx, to)
  end
  return {
    expressions = Set.get(ctx, "lldb.expressions"),
    initCommands = nonempty(Set.get(ctx, "lldb.init_commands")),
    preRunCommands = nonempty(Set.get(ctx, "lldb.pre_run_commands")),
    sourceMap = map,
  }
end

local function lldb(ctx, name, program, args, cwd, lang)
  return vim.tbl_extend("force", M.lldb_options(ctx), {
    type = "codelldb",
    request = "launch",
    name = name,
    program = program,
    args = args,
    cwd = Set.path(ctx, Set.get(ctx, "debug.cwd")) or cwd,
    env = strings(Set.get(ctx, "debug.env")),
    stopOnEntry = Set.get(ctx, "debug.stop_on_entry"),
    -- integrated: stdin/stdout in dap-ui's console (runInTerminal)
    terminal = console(ctx) and "console" or "integrated",
    -- lets codelldb offer C++ throw/catch exception breakpoints
    sourceLanguages = { lang or "cpp" },
  })
end

local function exe_entry(ctx, id, label, program, cwd, build)
  return {
    id = id,
    label = label,
    program = program,
    build = build,
    config = function(args) return lldb(ctx, vim.fs.basename(program), program, args, cwd) end,
  }
end

-- projectrc's build command (nil while the settings file is untrusted).
local function project_build(ctx)
  local cmd = Set.project(ctx, "build.cmd")
  if type(cmd) ~= "string" or cmd == "" then return nil end
  return spec(ctx, {
    cmd = cmd,
    cwd = Set.path(ctx, Set.project(ctx, "build.cwd")) or ctx.root,
    env = strings(Set.project(ctx, "build.env")),
    label = cmd,
  })
end

--- The top CMakeLists.txt of the project the buffer belongs to (a
--- subdirectory's is part of its parent's project).
function M.cmake_source(ctx)
  local src = vim.fs.root(file_of(ctx) ~= "" and file_of(ctx) or ctx.root, "CMakeLists.txt")
  if not src or not within(ctx.root, src) then return nil end
  while true do
    local parent = vim.fs.dirname(src)
    if parent == src or not within(ctx.root, parent) or not stat(parent .. "/CMakeLists.txt") then break end
    src = parent
  end
  return src
end

--- An existing build tree of `src` (detection only; the setting is applied
--- by the caller).
function M.cmake_build_dir(src)
  for _, d in ipairs(M.build_dirs) do
    if stat(src .. "/" .. d .. "/CMakeCache.txt") then return src .. "/" .. d end
  end
  for name, t in vim.fs.dir(src) do
    if t == "directory" and (name:match("^build") or name:match("^cmake%-build"))
      and stat(src .. "/" .. name .. "/CMakeCache.txt") then
      return src .. "/" .. name
    end
  end
end

-- The build tree to use: the project setting, else an existing one, else
-- build/ (to be configured).
local function cmake_tree(ctx, src)
  return Set.path(ctx, Set.project(ctx, "cmake.build_dir")) or M.cmake_build_dir(src) or src .. "/build"
end

local function cache_var(bdir, var)
  local f = io.open(bdir .. "/CMakeCache.txt", "r")
  if not f then return nil end
  for line in f:lines() do
    local v = line:match("^" .. var .. ":[^=]*=(.*)$")
    if v then
      f:close()
      return v
    end
  end
  f:close()
end

local function newest_index(reply)
  if not stat(reply) then return nil end
  local best
  for name in vim.fs.dir(reply) do
    if name:match("^index%-.*%.json$") and (not best or name > best) then best = name end
  end
  return best and reply .. "/" .. best
end

local warned = {}

--- Executables of a CMake project; nil when it isn't one, false when
--- configuring failed.
function M.cmake(ctx, build)
  local src = M.cmake_source(ctx)
  if not src then return nil end
  local bdir = cmake_tree(ctx, src)
  local query = bdir .. "/.cmake/api/v1/query/codemodel-v2"
  local reply = bdir .. "/.cmake/api/v1/reply"
  local extra = Set.get(ctx, "cmake.configure_args") or {}
  if not stat(bdir .. "/CMakeCache.txt") then
    touch(query)
    local cmd = { "cmake", "-S", src, "-B", bdir,
      "-DCMAKE_BUILD_TYPE=" .. Set.get(ctx, "cmake.build_type"), "-DCMAKE_EXPORT_COMPILE_COMMANDS=ON" }
    if not build(spec(ctx, { cmd = vim.list_extend(cmd, extra), cwd = src, label = "cmake configure" })) then
      return false
    end
  end
  if not stat(query) then touch(query) end
  local index = newest_index(reply)
  -- the reply is written by a configure run: redo one when the query is new
  -- or the top CMakeLists.txt changed since (a new target)
  if not index or mtime(index) < math.max(mtime(query), mtime(src .. "/CMakeLists.txt")) then
    local cmd = vim.list_extend({ "cmake", "-S", src, "-B", bdir }, extra)
    if not build(spec(ctx, { cmd = cmd, cwd = src, label = "cmake configure" })) then return false end
    index = newest_index(reply)
  end

  local btype = cache_var(bdir, "CMAKE_BUILD_TYPE") or ""
  if (btype == "Release" or btype == "MinSizeRel") and not warned[bdir] then
    warned[bdir] = true
    vim.notify(("%s is a %s build: no debug info. Use Debug or RelWithDebInfo."):format(rel(ctx.root, bdir), btype),
      vim.log.levels.WARN, { title = "debug" })
  end

  local idx = read_json(index)
  local cm = idx and idx.reply and idx.reply["codemodel-v2"]
  local model = cm and read_json(reply .. "/" .. cm.jsonFile)
  if not model or not model.configurations or not model.configurations[1] then
    vim.notify("No CMake File API reply in " .. rel(ctx.root, bdir), vim.log.levels.WARN, { title = "debug" })
    return false
  end
  local conf = model.configurations[1]
  for _, c in ipairs(model.configurations) do
    if c.name == btype then conf = c end
  end
  local entries = {}
  for _, t in ipairs(conf.targets or {}) do
    local tj = read_json(reply .. "/" .. t.jsonFile)
    local art = tj and tj.type == "EXECUTABLE" and tj.artifacts and tj.artifacts[1]
    if art then
      local program = art.path:sub(1, 1) == "/" and art.path or bdir .. "/" .. art.path
      local name = t.name
      entries[#entries + 1] = exe_entry(ctx, "cmake:" .. name, name .. "  (cmake)", program, ctx.root, function()
        local cmd = vim.list_extend({ "cmake", "--build", bdir, "--target", name }, Set.get(ctx, "cmake.build_args") or {})
        return spec(ctx, { cmd = cmd, cwd = src, label = name })
      end)
    end
  end
  table.sort(entries, function(a, b) return a.label < b.label end)
  if #entries == 0 then
    vim.notify("The CMake project has no executable targets", vim.log.levels.WARN, { title = "debug" })
  end
  return entries
end

--- The build of a CMake project (all targets), for running its tests; nil
--- when the buffer isn't in a configured CMake project.
function M.cmake_build_all(ctx)
  local src = M.cmake_source(ctx)
  local bdir = src and cmake_tree(ctx, src)
  if not bdir or not stat(bdir .. "/CMakeCache.txt") then return nil end
  local cmd = vim.list_extend({ "cmake", "--build", bdir }, Set.get(ctx, "cmake.build_args") or {})
  return spec(ctx, { cmd = cmd, cwd = src, label = "cmake --build " .. rel(ctx.root, bdir) })
end

-- Mach-O executables (not dylibs or dSYM companions), universal binaries and
-- ELF executables, by their header.
local function is_executable_binary(path)
  local f = io.open(path, "rb")
  if not f then return false end
  local h = f:read(20) or ""
  f:close()
  if #h < 18 then return false end
  local magic = h:sub(1, 4)
  if magic == "\207\250\237\254" then return h:byte(13) == 2 end -- MH_MAGIC_64, MH_EXECUTE
  if magic == "\202\254\186\190" then return true end -- fat binary
  if magic == "\127ELF" then return h:byte(17) == 2 or h:byte(17) == 3 end -- ET_EXEC / ET_DYN (PIE)
  return false
end

--- Executables under `dirs`, most recently built first.
function M.scan(dirs, depth)
  local cmd = { "find" }
  for _, d in ipairs(dirs) do
    if stat(d) then cmd[#cmd + 1] = d end
  end
  if #cmd == 1 then return {} end
  vim.list_extend(cmd, {
    "-maxdepth", tostring(depth or 4),
    "(", "-name", ".git", "-o", "-name", "node_modules", "-o", "-name", ".venv", "-o", "-name", "*.dSYM",
    "-o", "-name", "CMakeFiles", ")", "-prune",
    "-o", "-type", "f", "-perm", "-u+x", "-print",
  })
  local res = A.system(cmd, { text = true })
  local found, seen = {}, {}
  for p in (res.stdout or ""):gmatch("[^\n]+") do
    if not seen[p] and is_executable_binary(p) then
      seen[p] = true
      found[#found + 1] = { path = p, mtime = mtime(p) }
    end
  end
  table.sort(found, function(a, b) return a.mtime > b.mtime end)
  return found
end

--- A Makefile project or one with a projectrc build command: build (unless
--- the project turned that off and something is built), then offer the
--- executables found. nil when neither applies, false on failure.
function M.make(ctx, build)
  local dir = vim.fs.root(file_of(ctx) ~= "" and file_of(ctx) or ctx.root, { "Makefile", "makefile", "GNUmakefile" })
  if dir and not within(ctx.root, dir) then dir = nil end
  local pb = project_build(ctx)
  if not pb and not dir then return nil end
  local function mkspec()
    return project_build(ctx)
      or spec(ctx, { cmd = vim.list_extend({ "make" }, Set.get(ctx, "make.args") or {}), cwd = dir, label = "make" })
  end
  local dirs = {}
  for _, d in ipairs(Set.get(ctx, "debug.executables") or {}) do dirs[#dirs + 1] = Set.path(ctx, d) end
  if #dirs == 0 then dirs = { pb and ctx.root or dir } end
  local depth = Set.get(ctx, "debug.scan_depth")

  local fresh = false
  if Set.get(ctx, "debug.build_first") then
    if not build(mkspec()) then return false end
    fresh = true
  end
  local found = M.scan(dirs, depth)
  if #found == 0 and not fresh then
    if not build(mkspec()) then return false end
    fresh = true
    found = M.scan(dirs, depth)
  end
  local entries = {}
  for _, e in ipairs(found) do
    local entry = exe_entry(ctx, "exe:" .. e.path, rel(ctx.root, e.path), e.path, ctx.root, mkspec)
    entry.fresh = fresh -- just built; launch doesn't build it again
    entries[#entries + 1] = entry
  end
  if #entries == 0 then
    vim.notify("Built, but found no executables under " .. table.concat(vim.tbl_map(function(d)
      return rel(ctx.root, d)
    end, dirs), ", "), vim.log.levels.WARN, { title = "debug" })
  end
  return entries
end

--- The current C/C++ file compiled on its own with debug info (the project's
--- compiler and flags, plus a compile_flags.txt above it).
function M.single(ctx)
  local ext = file_of(ctx):match("%.([%w+]+)$")
  local lang = ext and SOURCE[ext:lower()]
  if not lang then return nil end
  local file = file_of(ctx)
  local stem = vim.fn.fnamemodify(file, ":t:r")
  -- the command and the binary it makes; the flags are in the name, so
  -- changing them builds a new binary instead of reusing a stale one
  local function plan()
    local cmd = { Set.get(ctx, "single.compiler") }
    vim.list_extend(cmd, Set.get(ctx, "single.flags") or {})
    local flags_dir = vim.fs.root(file, "compile_flags.txt")
    if flags_dir then
      for line in io.lines(flags_dir .. "/compile_flags.txt") do
        line = vim.trim(line)
        if line ~= "" then cmd[#cmd + 1] = line end
      end
    end
    local outdir = Set.path(ctx, Set.project(ctx, "single.output_dir")) or vim.fn.stdpath("cache") .. "/debugger/bin"
    local out = outdir .. "/" .. stem .. "-" .. vim.fn.sha256(file .. "\n" .. table.concat(cmd, "\n")):sub(1, 8)
    vim.list_extend(cmd, { file, "-o", out })
    return cmd, out, outdir
  end
  local compiler = Set.get(ctx, "single.compiler")
  return {
    id = "single",
    label = ("This file: %s  (%s -g)"):format(vim.fs.basename(file), compiler),
    program = function() return select(2, plan()) end,
    build = function()
      local cmd, out, outdir = plan()
      return spec(ctx, {
        cmd = cmd,
        cwd = vim.fs.dirname(file),
        label = vim.fs.basename(file),
        mkdir = outdir,
        up_to_date = function() return mtime(out) > mtime(file) end,
      })
    end,
    config = function(args) return lldb(ctx, stem, select(2, plan()), args, vim.fs.dirname(file), lang) end,
  }
end

---------------------------------------------------------------------------
-- Python

local function module_guess(ctx)
  local file = file_of(ctx)
  if file == "" or not within(ctx.root, file) then return "" end
  local mod = rel(ctx.root, file):gsub("%.py$", ""):gsub("/__init__$", ""):gsub("/", ".")
  return (mod:gsub("^src%.", ""))
end

--- justMyCode: <leader>dJ's choice this session, else the project's.
function M.just_my_code(ctx)
  if vim.g.debug_just_my_code ~= nil then return vim.g.debug_just_my_code end
  return Set.get(ctx, "python.just_my_code")
end

--- debugpy options shared by launch and attach configs.
function M.python_options(ctx)
  return { justMyCode = M.just_my_code(ctx), subProcess = Set.get(ctx, "python.subprocess") }
end

local function py(ctx, extra)
  local cfg = vim.tbl_extend("force", M.python_options(ctx), {
    type = "python",
    request = "launch",
    console = console(ctx) and "internalConsole" or "integratedTerminal",
    cwd = Set.path(ctx, Set.get(ctx, "debug.cwd")) or ctx.root,
    env = strings(Set.get(ctx, "debug.env")),
    stopOnEntry = Set.get(ctx, "debug.stop_on_entry"),
  }, extra)
  -- an explicit interpreter; otherwise dap-python asks lua/pyenv.lua
  local interp = Set.project(ctx, "python.interpreter")
  if interp then cfg.pythonPath = interp:find("/") and Set.path(ctx, interp) or interp end
  return cfg
end

function M.python(ctx)
  local list = {}
  local file = file_of(ctx)
  if file:match("%.py$") then
    local base = vim.fs.basename(file)
    list[#list + 1] = {
      id = "file",
      label = "This file: " .. base,
      config = function(args) return py(ctx, { name = base, program = file, args = args }) end,
    }
    if base:match("^test_") or base:match("_test%.py$") then
      list[#list + 1] = {
        id = "pytest-file",
        label = "pytest: " .. base,
        config = function(args)
          local a = vim.list_extend({ file }, Set.get(ctx, "python.pytest_args") or {})
          return py(ctx, { name = "pytest " .. base, module = "pytest", args = vim.list_extend(a, args or {}) })
        end,
      }
    end
  end
  list[#list + 1] = {
    id = "module",
    label = "Module…  (python -m)",
    config = function(args, opts)
      local S = require("debugger.state")
      local proj = S.project(ctx.root)
      local mod = proj.module or Set.get(ctx, "python.module")
      if opts.pick or not mod then
        mod = A.input({ prompt = "Module: ", default = mod or module_guess(ctx) })
        if not mod or mod == "" then return nil end
        proj.module = mod
        S.save("launch")
      end
      return py(ctx, { name = "-m " .. mod, module = mod, args = args })
    end,
  }
  return list
end

---------------------------------------------------------------------------

-- Launch configs projectrc.nvim inserted for this project (dap_sync).
function M.project_configs(ctx)
  local dap = require("dap")
  local fts = ctx.lang == "python" and { "python" } or { "c", "cpp" }
  local out, seen = {}, {}
  for _, ft in ipairs(fts) do
    for _, c in ipairs(dap.configurations[ft] or {}) do
      if c.project_root == ctx.root and not seen[c.name] then
        seen[c.name] = true
        local base = vim.deepcopy(c)
        out[#out + 1] = {
          id = "project:" .. c.name,
          label = c.name,
          project = true,
          program = type(base.program) == "string" and base.program or nil,
          build = base.type == "codelldb" and function() return project_build(ctx) end or nil,
          config = function(args)
            local cfg = vim.deepcopy(base)
            if args and #args > 0 then cfg.args = args end
            -- the project's settings fill in what the config leaves out
            if cfg.type == "codelldb" then
              cfg = vim.tbl_extend("keep", cfg, M.lldb_options(ctx), {
                terminal = console(ctx) and "console" or "integrated",
                stopOnEntry = Set.get(ctx, "debug.stop_on_entry"),
              })
            elseif cfg.type == "python" then
              cfg = vim.tbl_extend("keep", cfg, M.python_options(ctx), {
                console = console(ctx) and "internalConsole" or "integratedTerminal",
              })
            end
            return cfg
          end,
        }
      end
    end
  end
  return out
end

--- Everything debuggable from `ctx`; nil when a configure/build step failed.
function M.collect(ctx, build)
  local entries
  if ctx.lang == "python" then
    entries = M.python(ctx)
  else
    local found = M.cmake(ctx, build)
    if found == nil then found = M.make(ctx, build) end
    if found == false then return nil end
    entries = found or {}
    entries[#entries + 1] = M.single(ctx)
  end
  return vim.list_extend(M.project_configs(ctx), entries)
end

--- The entry `want` names (projectrc's debug.default_target): an id, a CMake
--- target, an executable's path or name, a launch config's name, or "file"
--- for this file.
function M.find(ctx, entries, want)
  if not want or want == "" then return nil end
  local path = Set.path(ctx, want)
  for _, e in ipairs(entries) do
    local prog = type(e.program) == "string" and e.program or nil
    if e.id == want or e.id == "cmake:" .. want or e.id == "project:" .. want
      or (want == "file" and e.id == "single")
      or (prog and (prog == path or vim.fs.basename(prog) == want)) then
      return e
    end
  end
end

return M
