-- Locating and reading the current project's package.json.

local changes = require("config.utils.change")
local history = require("config.features.package-json.history")

local M = {}

local notify_opts = { title = " Package.json" }
-- the dependencies are read from package.json each time: no cached list goes stale
local change = changes.new(notify_opts, { packages = {} })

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

--- Dependencies of `pkg` as installed under `root`: runtime first, then by name.
local function dependencies(root, pkg)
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

local function run_cmd(pm, script, args)
  if args ~= "" then
    local s = vim.fn.shellescape(script)
    local base = pm == "yarn" and ("yarn " .. s) or (pm .. " run " .. s)
    -- pnpm and bun hand a literal "--" on to the script, npm needs it
    local separator = (pm == "pnpm" or pm == "bun") and " " or " -- "
    return { "sh", "-c", base .. separator .. args }
  end

  return pm == "yarn" and { "yarn", script } or { pm, "run", script }
end

local function mutate_cmd(pm, action, names)
  local map = {
    npm = { uninstall = { "npm", "uninstall" }, update = { "npm", "update" } },
    yarn = { uninstall = { "yarn", "remove" }, update = { "yarn", "upgrade" } },
    pnpm = { uninstall = { "pnpm", "remove" }, update = { "pnpm", "update" } },
    bun = { uninstall = { "bun", "remove" }, update = { "bun", "update" } },
  }
  return vim.list_extend(vim.deepcopy(map[pm][action]), names)
end

local function run_label(script, args)
  return script .. (args ~= "" and (" -- " .. args) or "")
end

---@class PkgProject
---@field root string
---@field manager "npm"|"yarn"|"pnpm"|"bun"
local Project = {}
Project.__index = Project

--- The parsed package.json, nil when it cannot be read.
function Project:package()
  return read_json(self.root .. "/package.json")
end

--- Script names, most recently run first.
function Project:scripts()
  local pkg = self:package()
  local items = {}

  for name in pairs(pkg and pkg.scripts or {}) do
    table.insert(items, { name = name })
  end

  history.sort_scripts(items, history.script_order(self.root))

  return vim.tbl_map(function(i)
    return i.name
  end, items)
end

function Project:past_args(script)
  return history.past_args(self.root, script)
end

local function start(project, script, args)
  -- loaded here: it needs snacks, and this module is read on every FileType
  local output = require("config.features.package-json.output")
  local title = project.manager .. " run " .. script

  output.run_with_output(project.root, run_cmd(project.manager, script, args), title, run_label(script, args))
end

--- Run a script and remember that it ran.
function Project:run(script, args)
  history.record(self.root, script, args)
  start(self, script, args)
end

--- Run the last one again. False when nothing was run yet.
function Project:rerun()
  local script, args = history.last_run(self.root)

  if not script then
    return false
  end

  start(self, script, args)

  return true
end

function Project:dependencies()
  return dependencies(self.root, self:package() or {})
end

---@param action "uninstall"|"update"
---@param names string[]
---@return string[] argv
function Project:command(action, names)
  return mutate_cmd(self.manager, action, names)
end

--- How item actions on the dependencies are done, see config/utils/item_actions.lua.
---@param reopen fun() called once the packages have changed
function Project:actions(reopen)
  local root = self.root

  return {
    kind = "packages",
    reopen = reopen,
    notify = notify_opts,
    cwd = root,
    change = function(kind, subjects, words)
      change.each(kind, subjects, vim.tbl_extend("force", words, { cwd = root }))
    end,
  }
end

---@param root string
---@return PkgProject
function M.at(root)
  return setmetatable({ root = root, manager = get_pkg_manager(root) }, Project)
end

--- The project of the current buffer; says so when there is none.
---@return PkgProject?
function M.current()
  local root = find_pkg_root()

  if not root then
    vim.notify("No package.json found", vim.log.levels.WARN, notify_opts)
    return
  end

  return M.at(root)
end

M.notify_opts = notify_opts
M.find_pkg_root = find_pkg_root

return M
