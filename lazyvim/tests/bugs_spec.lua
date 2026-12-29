-- Run from lazyvim/: nvim --headless -u NONE -l tests/bugs_spec.lua
package.path = "lua/?.lua;lua/?/init.lua;" .. package.path
local here = vim.fn.getcwd()

local picked
package.loaded.snacks = {
  notify = function() end,
  picker = {
    pick = function(opts)
      picked = opts
    end,
  },
}
_G.Snacks = package.loaded.snacks

local utils = require("config.utils")
local execs, menu, action
utils.exec_async = function(cmd, opts)
  table.insert(execs, { cmd = cmd, opts = opts })
end
local real_menu_picker = utils.menu_picker
require("config.utils.layout").custom_layout = function(o)
  return o
end
utils.menu_picker = function(items, on_choice)
  menu = { items = items, choose = on_choice }
end
utils.action_menu = function(_, ctx, run)
  action = { ctx = ctx, run = run }
end
utils.custom_layout = function(o)
  return o
end
utils.picker_selection = function()
  return { { name = "a" } }
end
local run = utils.run
utils.run = function(cmd, opts, cb)
  if cmd[1] ~= "gh" then
    return run(cmd, opts, cb)
  end
  vim.schedule(function()
    cb({ code = 0, stdout = "me\n", stderr = "" })
  end)
end
utils.system_async = function()
  return function(cb)
    cb({ { name = "ci", id = 1, state = "active" } })
  end
end

local function sh(dir, ...)
  local res = vim.system({ ... }, { cwd = dir, text = true }):wait()
  assert(res.code == 0, res.stderr)
  return res.stdout
end

local function repo(branch)
  local dir = vim.fn.tempname()
  vim.fn.mkdir(dir, "p")
  sh(dir, "git", "init", "-q", "-b", branch)
  sh(dir, "git", "-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "--allow-empty", "-m", "x")
  return dir
end

local function project(deps)
  local dir = vim.fn.tempname()
  vim.fn.mkdir(dir, "p")
  vim.fn.writefile({ vim.json.encode({ dependencies = deps }) }, dir .. "/package.json")
  return dir
end

local failed = 0
local function case(name, fn)
  execs, menu, action, picked = {}, nil, nil, nil
  local ok, err = pcall(fn)
  if not ok then
    failed = failed + 1
    print("FAIL " .. name .. ": " .. tostring(err) .. "\n")
  end
  vim.cmd("silent! %bwipeout!")
  vim.fn.chdir(here)
end

local function wait(cond)
  assert(vim.wait(2000, cond), "timed out")
end

case("editor_input shows its title", function()
  utils.editor_input(" Amend ", {}, function() end)
  local title = vim.api.nvim_win_get_config(0).title
  assert(title[1][1] == " Amend ", vim.inspect(title))
end)

case("delete picker offers local branches only", function()
  local remote, dir = repo("main"), vim.fn.tempname()
  sh(remote, "git", "branch", "remote-only")
  sh(here, "git", "clone", "-q", remote, dir)
  sh(dir, "git", "branch", "local-one")
  vim.fn.chdir(dir)

  require("config.features.git.git").git_delete_branch()
  wait(function()
    return menu
  end)

  local names = vim.tbl_map(function(i)
    return i.text
  end, menu.items)
  assert(vim.deep_equal(names, { "local-one" }), vim.inspect(names))
end)

case("workflow dispatch uses the branch of the repo in cwd", function()
  vim.fn.chdir(repo("mine"))
  vim.b.gitsigns_head = "other-repo-branch"
  require("config.features.git.actions").gh_workflow_dispatch()
  wait(function()
    return menu
  end)
  menu.choose(menu.items[1])
  assert(vim.deep_equal(execs[1].cmd, { "gh", "workflow", "run", "1", "--ref", "mine" }), vim.inspect(execs[1].cmd))
end)

case("workflow dispatch stops on a detached HEAD", function()
  local dir = repo("main")
  sh(dir, "git", "checkout", "-q", "--detach")
  vim.fn.chdir(dir)
  require("config.features.git.actions").gh_workflow_dispatch()
  wait(function()
    return menu
  end)
  menu.choose(menu.items[1])
  assert(#execs == 0, vim.inspect(execs[1] and execs[1].cmd))
end)

case("pnpm gets no literal -- before script args", function()
  local packages = require("config.features.package-json.utils")
  local cmd = packages.run_cmd("pnpm", "build", "--watch")
  assert(cmd[3] == "pnpm run 'build' --watch", cmd[3])
  assert(packages.run_cmd("npm", "build", "--watch")[3] == "npm run 'build' -- --watch", "npm needs the --")
end)

case("package picker reopens on the same project", function()
  local first, second = project({ a = "1", b = "1" }), project({ c = "1" })
  vim.cmd("edit " .. first .. "/package.json")
  local fake_menu_picker = utils.menu_picker
  utils.menu_picker = real_menu_picker
  require("config.features.package-json").pick_packages()
  local title = picked.layout.title[1][1]

  picked.confirm({
    close = function() end,
    selected = function()
      return { { name = "a" } }
    end,
  })
  wait(function()
    return action
  end)
  action.run("update", action.ctx)

  vim.cmd("edit " .. second .. "/package.json")
  picked = nil
  execs[1].opts.on_success()
  assert(picked.layout.title[1][1] == title, picked.layout.title[1][1])
  utils.menu_picker = fake_menu_picker
end)

case("dbab key has a description", function()
  local key = dofile("lua/plugins/dbab.lua").keys[1]
  assert(key.desc == "Open DB", vim.inspect(key))
end)

assert(failed == 0, failed .. " case(s) failed")
print("bugs_spec: ok")
