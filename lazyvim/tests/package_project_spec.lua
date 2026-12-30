package.path = "tests/?.lua;" .. package.path
local H = require("helpers")

vim.env.XDG_DATA_HOME = vim.fn.tempname()
vim.fn.mkdir(vim.fn.stdpath("data"), "p")

local ran = {}
package.loaded["config.features.package-json.output"] = {
  run_with_output = function(root, cmd, title, label)
    ran[#ran + 1] = { root = root, cmd = cmd, title = title, label = label }
  end,
}

local commands = {}
H.processes(function(argv, opts)
  commands[#commands + 1] = { argv = argv, cwd = opts.cwd }
  return ""
end)

local project = require("config.features.package-json.project")

local function make(lockfile, pkg)
  local root = vim.fn.tempname()
  vim.fn.mkdir(root .. "/.git", "p")
  vim.fn.writefile(
    { vim.json.encode(pkg or { scripts = { build = "x", test = "y", lint = "z" } }) },
    root .. "/package.json"
  )

  if lockfile then
    vim.fn.writefile({}, root .. "/" .. lockfile)
  end

  ran, commands = {}, {}

  return project.at(root), root
end

local MANAGERS = {
  {
    lock = nil,
    pm = "npm",
    plain = { "npm", "run", "build" },
    args = "npm run 'build' -- -w",
    remove = "uninstall",
    update = "update",
  },
  {
    lock = "yarn.lock",
    pm = "yarn",
    plain = { "yarn", "build" },
    args = "yarn 'build' -- -w",
    remove = "remove",
    update = "upgrade",
  },
  {
    lock = "pnpm-lock.yaml",
    pm = "pnpm",
    plain = { "pnpm", "run", "build" },
    args = "pnpm run 'build' -w",
    remove = "remove",
    update = "update",
  },
  {
    lock = "bun.lock",
    pm = "bun",
    plain = { "bun", "run", "build" },
    args = "bun run 'build' -w",
    remove = "remove",
    update = "update",
  },
}

H.test("each manager is found by its lockfile and gets its own argv", function()
  for _, m in ipairs(MANAGERS) do
    local p, root = make(m.lock)
    H.eq(m.pm, p.manager)

    p:run("build", "")
    p:run("build", "-w")
    H.eq(m.plain, ran[1].cmd)
    H.eq({ "sh", "-c", m.args }, ran[2].cmd)
    H.eq({ root, m.pm .. " run build", "build -- -w" }, { ran[2].root, ran[2].title, ran[2].label })

    p:change("uninstall", { "a", "b" }, function() end)
    p:change("update", { "a" }, function() end)
    H.flush()
    H.eq({ argv = { m.pm, m.remove, "a", "b" }, cwd = root }, commands[1])
    H.eq({ argv = { m.pm, m.update, "a" }, cwd = root }, commands[2])
  end
end)

H.test("history: recent scripts first, their args, and the last run", function()
  local p, root = make()

  H.eq(false, p:rerun())
  p:run("test", "-a")
  p:run("lint", "")
  p:run("test", "-b")

  local again = project.at(root)
  H.eq({ "test", "lint", "build" }, again:scripts())
  H.eq({ "-b", "-a" }, again:past_args("test"))

  ran = {}
  H.eq(true, again:rerun())
  H.eq({ "sh", "-c", "npm run 'test' -- -b" }, ran[1].cmd)
end)

H.test("dependencies list runtime first, with what is installed", function()
  local p, root = make(nil, { dependencies = { b = "^1" }, devDependencies = { a = "^2" } })
  vim.fn.mkdir(root .. "/node_modules/b", "p")
  vim.fn.writefile({ '{"version":"1.2.3"}' }, root .. "/node_modules/b/package.json")

  H.eq(
    { { "b", "1.2.3", false }, { "a", "—", true } },
    vim.tbl_map(function(d)
      return { d.name, d.version, d.is_dev }
    end, p:dependencies())
  )
end)

H.test("a damaged history file reads as no history", function()
  local p = make()
  vim.fn.writefile({ "{ nope" }, vim.fn.stdpath("data") .. "/pkgjson_args_history.json")

  H.eq(false, p:rerun())
end)

H.done()
