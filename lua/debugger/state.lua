-- Small JSON stores under stdpath("state")/debugger/: what each project last
-- debugged (`launch.json`: target, args per target, Python module) and the
-- breakpoints of every file (`breakpoints.json`).

local M = {}

local dir = vim.fn.stdpath("state") .. "/debugger"
local cache = {}

---@return table
function M.load(name)
  if cache[name] then return cache[name] end
  local data = {}
  local f = io.open(dir .. "/" .. name .. ".json", "r")
  if f then
    local ok, decoded = pcall(vim.json.decode, f:read("*a"))
    f:close()
    if ok and type(decoded) == "table" then data = decoded end
  end
  cache[name] = data
  return data
end

function M.save(name)
  local data = cache[name]
  if not data then return end
  vim.fn.mkdir(dir, "p")
  local tmp = dir .. "/" .. name .. ".json.tmp"
  local f = io.open(tmp, "w")
  if not f then return end
  f:write(vim.json.encode(data))
  f:close()
  vim.uv.fs_rename(tmp, dir .. "/" .. name .. ".json")
end

--- The launch memory of one project root (created on demand).
function M.project(root)
  local data = M.load("launch")
  data[root] = data[root] or {}
  local p = data[root]
  p.args = p.args or vim.empty_dict()
  return p
end

return M
