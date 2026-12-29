-- Locating and reading the current project's package.json.

local M = {}

local notify_opts = { title = " Package.json" }

---@param buf? integer  buffer whose file locates package.json (default: current)
local function find_pkg_root(buf)
  local name = vim.api.nvim_buf_get_name(buf or 0)
  local base = name ~= "" and vim.fn.fnamemodify(name, ":p:h") or "."
  local path = vim.fn.findfile("package.json", base .. ";")

  if path == "" then
    return nil
  end

  return vim.fn.fnamemodify(path, ":p:h")
end

local function read_json(path)
  local f = io.open(path, "r")

  if not f then
    return nil
  end

  local content = f:read("*a")
  f:close()
  local ok, data = pcall(vim.json.decode, content)

  if not ok then
    vim.notify("Failed to parse JSON: " .. path, vim.log.levels.DEBUG, notify_opts)
    return nil
  end

  return data
end

local LOCKFILES = {
  { file = "yarn.lock", pm = "yarn" },
  { file = "pnpm-lock.yaml", pm = "pnpm" },
  { file = "package-lock.json", pm = "npm" },
  { file = "bun.lock", pm = "bun" },
  { file = "bun.lockb", pm = "bun" },
}

-- the nearest lockfile wins, searching up to the repo root (workspaces keep it there)
local function get_pkg_manager(root)
  local repo = vim.fs.root(root, ".git") or root
  local dir = root

  while true do
    for _, lock in ipairs(LOCKFILES) do
      if vim.fn.filereadable(dir .. "/" .. lock.file) == 1 then
        return lock.pm
      end
    end

    local parent = vim.fs.dirname(dir)

    if dir == repo or parent == dir then
      return "npm"
    end

    dir = parent
  end
end

local function require_root()
  local root = find_pkg_root()

  if not root then
    vim.notify("No package.json found", vim.log.levels.WARN, notify_opts)
  end

  return root
end

--- Dependencies of `pkg` as installed under `root`: runtime first, then by name.
function M.dependencies(root, pkg)
  local items = {}

  local function collect(deps, is_dev)
    for name, spec in pairs(deps or {}) do
      local info = read_json(root .. "/node_modules/" .. name .. "/package.json")
      local repo = info and info.repository

      local homepage = (info and info.homepage)
        or (type(repo) == "string" and repo)
        or (type(repo) == "table" and repo.url)
        or nil

      table.insert(items, {
        name = name,
        spec = spec,
        version = info and info.version or "—",
        description = info and info.description or "",
        license = type(info and info.license) == "string" and info.license or "—",
        homepage = homepage,
        is_dev = is_dev,
      })
    end
  end

  collect(pkg.dependencies, false)
  collect(pkg.devDependencies, true)

  table.sort(items, function(a, b)
    if a.is_dev ~= b.is_dev then
      return not a.is_dev
    end

    return a.name < b.name
  end)

  return items
end

M.notify_opts = notify_opts
M.find_pkg_root = find_pkg_root
M.read_json = read_json
M.get_pkg_manager = get_pkg_manager
M.require_root = require_root

return M
