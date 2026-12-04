-- Every debugger option, as projectrc.nvim settings: the Debug tab of the
-- project float (<leader>,), stored in the project's .nvim/settings.json,
-- per filetype where it makes sense (`f` in the float: "[cpp]": { … }).
--
-- This file is the one definition: `M.schema` is handed to projectrc's
-- setup({ settings }) (lua/plugins/projectrc.lua), its `inherited` shows the
-- default the debugger will use, and `M.get(ctx, key)` is how lua/debugger
-- reads a value (the project's, else that same default). Settings that run
-- something are `exec`: projectrc ignores them until the settings file is
-- trusted, and the debugger says so once instead of silently using defaults.
--
-- Loaded at startup by the projectrc spec, so nothing here requires nvim-dap.

local M = {}

local TAB = "Debug"

local function file_of(ctx) return ctx.file or ctx.path or "" end

-- "c" for C sources (by filetype, else extension), "cpp" otherwise
local function lang_of(ctx)
  if ctx.ft == "c" or ctx.ft == "objc" then return "c" end
  local ext = file_of(ctx):match("%.(%w+)$")
  return (ext == "c" or ext == "m") and "c" or "cpp"
end

local function rel(root, p)
  if p and p:sub(1, #root + 1) == root .. "/" then return p:sub(#root + 2) end
  return p and vim.fn.fnamemodify(p, ":~") or nil
end

local FLAGS = {
  cpp = { "-std=c++20", "-g", "-O0", "-Wall", "-Wextra", "-fno-omit-frame-pointer" },
  c = { "-std=c17", "-g", "-O0", "-Wall", "-Wextra", "-fno-omit-frame-pointer" },
}

-- key → default value, or fun(ctx) -> value, origin
M.defaults = {
  ["debug.build_first"] = true,
  ["debug.save_before_build"] = true,
  ["debug.default_target"] = function() return nil, "ask the first time" end,
  ["debug.cwd"] = function() return nil, "project root; one file: its folder" end,
  ["debug.env"] = function() return nil, "inherited from Neovim" end,
  ["debug.stop_on_entry"] = false,
  ["debug.console"] = "integrated",
  ["debug.exception_filters"] = function() return nil, "<leader>dE's choice, else the adapter's" end,
  ["debug.open_ui"] = true,
  ["debug.close_on_exit"] = false,
  ["debug.overrides"] = function() return nil, "none" end,

  ["cmake.build_dir"] = function(ctx)
    local T = require("debugger.targets")
    local src = T.cmake_source(ctx)
    if not src then return nil, "not a CMake project" end
    local found = T.cmake_build_dir(src)
    if found then return rel(ctx.root, found), "found" end
    return rel(ctx.root, src .. "/build"), "configured on first debug"
  end,
  ["cmake.build_type"] = "Debug",
  ["cmake.configure_args"] = function() return {}, "none" end,
  ["cmake.build_args"] = { "--parallel" },
  ["make.args"] = function() return {}, "none" end,
  ["debug.executables"] = function() return nil, "the Makefile's folder (or the project)" end,
  ["debug.scan_depth"] = 4,
  ["single.compiler"] = function(ctx)
    local lang = lang_of(ctx)
    return lang == "c" and "clang" or "clang++", "default for " .. lang
  end,
  ["single.flags"] = function(ctx)
    local lang = lang_of(ctx)
    return vim.deepcopy(FLAGS[lang]), "default for " .. lang
  end,
  ["single.output_dir"] = function() return nil, "Neovim's cache" end,

  ["lldb.expressions"] = "simple",
  ["lldb.init_commands"] = function() return {}, "none" end,
  ["lldb.pre_run_commands"] = function() return {}, "none" end,
  ["lldb.source_map"] = function() return nil, "none" end,

  ["python.interpreter"] = function(ctx)
    local ok, py = pcall(function() return require("pyenv").find(file_of(ctx) ~= "" and file_of(ctx) or ctx.root) end)
    if not ok then return nil, "pyenv" end
    return rel(ctx.root, py.python), "pyenv: " .. py.source
  end,
  ["python.just_my_code"] = true,
  ["python.subprocess"] = true,
  ["python.module"] = function() return nil, "the last one, else guessed from the file" end,
  ["python.pytest_args"] = function() return {}, "none" end,
}

--- The default for `key` in `ctx` (debugger ctx or projectrc's), and where
--- it comes from.
function M.default(key, ctx)
  local d = M.defaults[key]
  if type(d) == "function" then return d(ctx) end
  return vim.deepcopy(d), "default"
end

local function row(key, section, label, type, desc, extra)
  local s = { key = key, tab = TAB, section = section, label = label, type = type, desc = desc }
  for k, v in pairs(extra or {}) do s[k] = v end
  s.inherited = function(ctx) return M.default(key, ctx) end
  return s
end

local LAUNCH, CBUILD, LLDB, PY = "Launch", "C/C++ build", "C/C++ debugger (codelldb)", "Python (debugpy)"

M.schema = {
  -- Launch
  row("debug.build_first", LAUNCH, "Build before debugging", "bool",
    "Build the target (CMake, make, the compiler) before each launch. Off: launch what is built; a missing binary is still built."),
  row("debug.save_before_build", LAUNCH, "Save buffers before a build", "bool",
    "Write modified buffers before building, as an IDE does."),
  row("debug.default_target", LAUNCH, "Default target", "string",
    "What <leader>dc debugs before anything is remembered: a CMake target, an executable (relative path or name), file, module, pytest-file, or a launch configuration's name."),
  row("debug.cwd", LAUNCH, "Program working directory", "string",
    "Relative to the project, or ${workspaceFolder} / ${fileDirname}. Default: the project root; a single file runs in its folder."),
  row("debug.env", LAUNCH, "Program environment", "dict",
    "Environment variables for the program being debugged (C/C++ and Python).", { exec = true }),
  row("debug.stop_on_entry", LAUNCH, "Stop on entry", "bool",
    "Pause at the program's first line instead of the first breakpoint."),
  row("debug.console", LAUNCH, "Program I/O", "enum",
    "integrated: the program runs in the Console pane and can read input. console: output only, in the debug console (no stdin).",
    { values = { "integrated", "console" } }),
  row("debug.exception_filters", LAUNCH, "Exception breakpoints", "list",
    "Filters on from the start, e.g. [\"raised\", \"uncaught\"] (Python) or [\"cpp_throw\"] (codelldb). Per filetype with f.",
    { ft = true }),
  row("debug.open_ui", LAUNCH, "Open the UI on start", "bool",
    "Open the debug UI when a session starts (<leader>du toggles it any time)."),
  row("debug.close_on_exit", LAUNCH, "Close the UI on exit", "bool",
    "Close the debug UI when the program ends. Off keeps it, and the program's output, until <leader>dx."),
  row("debug.overrides", LAUNCH, "Launch config overrides", "json",
    "Merged into every launch config the debugger builds (any adapter field), per filetype with f, e.g. [python]: {\"django\": true}.",
    { exec = true, ft = true }),

  -- C/C++ build
  row("cmake.build_dir", CBUILD, "CMake build directory", "string",
    "The build tree, relative to the project. Default: the first existing build/, build/debug, cmake-build-debug…, else build/ (configured on first debug)."),
  row("cmake.build_type", CBUILD, "CMake build type", "enum",
    "CMAKE_BUILD_TYPE when the debugger configures a new build tree. Release and MinSizeRel have no debug info.",
    { values = { "Debug", "RelWithDebInfo", "Release", "MinSizeRel" } }),
  row("cmake.configure_args", CBUILD, "CMake configure arguments", "list",
    "Added to cmake -S/-B, e.g. [\"-G\", \"Ninja\", \"-DUSE_FOO=ON\"].", { exec = true }),
  row("cmake.build_args", CBUILD, "CMake build arguments", "list",
    "Added to cmake --build <dir> --target <name>, e.g. [\"--parallel\", \"8\"] or [\"--\", \"-k\"].", { exec = true }),
  row("make.args", CBUILD, "make arguments", "list",
    "Makefile projects run make <args>, e.g. [\"-j8\", \"DEBUG=1\"]. The Build tab's command is used instead when set.",
    { exec = true }),
  row("debug.executables", CBUILD, "Executable folders", "list",
    "Where to look for programs after make / the build command, relative to the project, e.g. [\"bin\", \"out\"]."),
  row("debug.scan_depth", CBUILD, "Executable search depth", "int",
    "How many folders deep that search goes."),
  row("single.compiler", CBUILD, "One-file compiler", "string",
    "Compiler for \"This file\" (a file debugged on its own). Per filetype with f.", { exec = true, ft = true }),
  row("single.flags", CBUILD, "One-file flags", "list",
    "Flags for \"This file\"; keep -g. A compile_flags.txt above the file is added after them. Per filetype with f.",
    { exec = true, ft = true }),
  row("single.output_dir", CBUILD, "One-file output folder", "string",
    "Where \"This file\" binaries go, relative to the project or absolute. Default: stdpath('cache')/debugger/bin."),

  -- codelldb
  row("lldb.expressions", LLDB, "Expression evaluator", "enum",
    "For watches, hover and the REPL. simple: fast, Python-like. native: LLDB's C++ evaluator (method calls like v.size()). python: LLDB's Python.",
    { values = { "simple", "native", "python" } }),
  row("lldb.init_commands", LLDB, "LLDB init commands", "list",
    "Run before the target is created (initCommands), e.g. [\"settings set target.x86-disassembly-flavor intel\"].",
    { exec = true }),
  row("lldb.pre_run_commands", LLDB, "LLDB pre-run commands", "list",
    "Run just before launch or attach (preRunCommands), e.g. [\"process handle SIGPIPE -s false\"].", { exec = true }),
  row("lldb.source_map", LLDB, "Source map", "dict",
    "Remaps paths recorded at build time to local ones (sourceMap): {\"/build/src\": \"src\"}; local paths relative to the project."),

  -- Python
  row("python.interpreter", PY, "Interpreter", "string",
    "The Python that runs the program, relative to the project or absolute. Default: the project venv (lua/pyenv.lua).",
    { exec = true }),
  row("python.just_my_code", PY, "Just my code", "bool",
    "Step only through your code; off steps into libraries too. <leader>dJ flips it for this session."),
  row("python.subprocess", PY, "Debug subprocesses", "bool",
    "Follow child processes (multiprocessing, subprocess) into the debugger."),
  row("python.module", PY, "Default module", "string",
    "What \"Module… (python -m)\" runs when nothing is remembered, e.g. app.cli."),
  row("python.pytest_args", PY, "pytest arguments", "list",
    "Put before your args for \"pytest: this file\", e.g. [\"-x\", \"-s\"]."),
}

---------------------------------------------------------------------------
-- reading

local warned = {}

-- One message per project (and filetype) listing every debug setting the
-- untrusted file holds, so nothing is ignored silently.
local function untrusted(ctx)
  local id = ctx.root .. "\0" .. (ctx.ft or "")
  if warned[id] then return end
  warned[id] = true
  local prc = require("projectrc")
  local keys = {}
  for _, s in ipairs(M.schema) do
    if s.exec and prc.get_at(ctx.root, ctx.ft, s.key, true) ~= nil then keys[#keys + 1] = s.key end
  end
  for _, k in ipairs({ "build.cmd", "build.env" }) do
    if prc.get_at(ctx.root, ctx.ft, k, true) ~= nil then keys[#keys + 1] = k end
  end
  vim.schedule(function()
    vim.notify(("%s/.nvim/settings.json isn't trusted, so the debugger ignores %s. Trust it with T in <leader>,"):format(
      vim.fn.fnamemodify(ctx.root, ":~"), table.concat(keys, ", ")), vim.log.levels.WARN, { title = "debug" })
  end)
end

-- a trusted file starts a fresh warning cycle if it becomes untrusted again
vim.api.nvim_create_autocmd("User", {
  pattern = "ProjectRCChanged",
  callback = function() warned = {} end,
})

--- Only the project's own value for `key` (its filetype override first), nil
--- when unset or, for a setting that runs something, untrusted (said once).
function M.project(ctx, key)
  local ok, prc = pcall(require, "projectrc")
  local schema = ok and package.loaded["projectrc.schema"]
  local s = schema and schema.by_key[key]
  if not s then return nil end
  local v = prc.get_at(ctx.root, ctx.ft, key)
  if v ~= nil then return vim.deepcopy(v) end
  if s.exec and prc.get_at(ctx.root, ctx.ft, key, true) ~= nil then untrusted(ctx) end
end

--- The project's value for `key`, else the default. `ctx` needs `root`,
--- `ft`, and `file` for file-dependent defaults.
function M.get(ctx, key)
  local v = M.project(ctx, key)
  if v ~= nil then return v end
  return (M.default(key, ctx))
end

--- A path setting resolved: ${workspaceFolder}, ${fileDirname}, ${file},
--- relative to the project root, `~` expanded.
function M.path(ctx, p)
  if not p or p == "" then return nil end
  local file = file_of(ctx)
  p = p:gsub("%${workspaceFolder}", ctx.root)
    :gsub("%${fileDirname}", file ~= "" and vim.fs.dirname(file) or ctx.root)
    :gsub("%${file}", file)
  -- (not vim.fn.expand: it would turn % and # into buffer names)
  if p:sub(1, 1) ~= "/" and p:sub(1, 1) ~= "~" then p = ctx.root .. "/" .. p end
  return vim.fs.normalize(p)
end

return M
