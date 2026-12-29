-- Run from lazyvim/: nvim --headless -u NONE -l tests/project_spec.lua
package.path = "lua/?.lua;lua/?/init.lua;" .. package.path

local project = require("config.features.package-json.project")

local root = vim.fn.tempname()
vim.fn.mkdir(root .. "/node_modules/b", "p")
vim.fn.writefile(
  { vim.json.encode({ version = "1.2", license = "MIT", repository = { url = "git+https://h/b.git" } }) },
  root .. "/node_modules/b/package.json"
)

local deps = project.dependencies(root, { devDependencies = { a = "^1" }, dependencies = { c = "2", b = "^1" } })
local names = vim.tbl_map(function(d)
  return d.name
end, deps)
assert(vim.deep_equal(names, { "b", "c", "a" }), "runtime first, then by name: " .. vim.inspect(names))
assert(deps[1].version == "1.2" and deps[1].license == "MIT" and deps[1].homepage == "git+https://h/b.git")
assert(deps[2].version == "—" and deps[2].homepage == nil and deps[2].description == "")
assert(deps[3].is_dev and not deps[1].is_dev and deps[3].spec == "^1")
assert(#project.dependencies(root, {}) == 0)

-- a workspace package takes the manager of the nearest lockfile above it, inside the repo
local function mkdir(path)
  vim.fn.mkdir(path, "p")
  return path
end
local function touch(path)
  vim.fn.writefile({ "" }, path)
end

local outer = mkdir(vim.fn.tempname())
touch(outer .. "/yarn.lock")
local repo = mkdir(outer .. "/repo")
mkdir(repo .. "/.git")
local pkg = mkdir(repo .. "/packages/app")
assert(project.get_pkg_manager(pkg) == "npm", "must not look above the repo")

touch(repo .. "/pnpm-lock.yaml")
assert(project.get_pkg_manager(pkg) == "pnpm", "lockfile at the workspace root")

touch(pkg .. "/package-lock.json")
assert(project.get_pkg_manager(pkg) == "npm", "the nearest lockfile wins")

-- bun
local logic = require("config.features.package-json.utils")
for _, lockfile in ipairs({ "bun.lock", "bun.lockb" }) do
  local dir = mkdir(vim.fn.tempname())
  touch(dir .. "/" .. lockfile)
  assert(project.get_pkg_manager(dir) == "bun", lockfile)
end
assert(vim.deep_equal(logic.run_cmd("bun", "test", ""), { "bun", "run", "test" }))
assert(logic.run_cmd("bun", "test", "-w")[3] == "bun run 'test' -w")
assert(vim.deep_equal(logic.mutate_cmd("bun", "uninstall", { "a" }), { "bun", "remove", "a" }))
assert(vim.deep_equal(logic.mutate_cmd("bun", "update", { "a" }), { "bun", "update", "a" }))

print("project_spec: ok")
