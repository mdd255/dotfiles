package.path = "tests/?.lua;" .. package.path
local H = require("helpers")

local world

local function reset(over)
  world = vim.tbl_extend("force", {
    title = "My change",
    origin_ref = "origin/develop",
    head = "feature",
    local_sha = "aaa",
    remote_sha = "aaa",
    push_ok = true,
    form = { target = "feature", base = "develop", title = "T", body = "B", reviewers = "", label = "" },
    commands = {},
    dirs = {},
    asked = {},
    created = 0,
    dropped = 0,
  }, over or {})
end

H.processes(function(argv, opts)
  local verb = argv[2]
  world.dirs[opts.cwd or "current"] = true

  if verb == "fetch" then
    return ""
  elseif verb == "merge-base" then
    return world.behind and "" or false
  end

  if verb == "log" then
    return world.title and (world.title .. "\n") or false
  elseif verb == "symbolic-ref" then
    return world.origin_ref and (world.origin_ref .. "\n") or false
  elseif verb == "rev-parse" then
    return world.local_sha and (world.local_sha .. "\n") or false
  end

  -- as git does: a bare name also matches the tail of a longer branch name
  local lines = {}

  if argv[5]:sub(1, 11) ~= "refs/heads/" and world.namesake_sha then
    lines[#lines + 1] = world.namesake_sha .. "\trefs/heads/x/feature"
  end

  if world.remote_sha then
    lines[#lines + 1] = world.remote_sha .. "\trefs/heads/feature"
  end

  return table.concat(lines, "\n")
end)

local exec = require("config.utils.exec")
exec.exec_async = function(cmd, opts)
  world.dirs[opts.cwd or "current"] = true
  world.commands[#world.commands + 1] = cmd

  if cmd[2] == "push" and not world.push_ok then
    opts.on_failure()
  else
    opts.on_success()
  end
end

package.loaded["config.utils.form"] = {
  form = function(opts)
    world.defaults = {}

    for _, f in ipairs(opts.fields) do
      world.defaults[f.key] = f.value

      if f.items then
        f.items(function() end, vim.deepcopy(world.form))
      end
    end

    opts.on_submit(vim.deepcopy(world.form))
  end,
}
package.loaded["snacks"] = { notifier = { hide = function() end } }
package.loaded["config.features.git.branches"] = {
  get_branches = function(opts, cb)
    world.asked[#world.asked + 1] = "branches " .. tostring(opts.root)
    cb({})
  end,
}
package.loaded["config.features.git.reviewers"] = {
  collaborators = {
    get = function(cb, _, root)
      world.asked[#world.asked + 1] = "reviewers " .. tostring(root)
      cb({})
    end,
  },
}
package.loaded["config.features.git.context"] = {
  notify_opts = {},
  branch = function(cb, root)
    world.asked[#world.asked + 1] = "head " .. tostring(root)
    cb(world.head)
  end,
}
package.loaded["config.features.git.prs"] = {
  drop = function()
    world.dropped = world.dropped + 1
  end,
}
package.loaded["config.features.git.runs"] = { drop = function() end }

package.loaded["config.features.git.repo_gh"] = {
  ensure = function(action)
    action()
  end,
  under_account = function(_, _, _, action)
    action()
  end,
}

local pr_create = require("config.features.git.pr_create")

local function run(over)
  reset(over)
  pr_create.run(function()
    world.created = world.created + 1
  end)
  vim.wait(100)
  return vim.tbl_map(function(c)
    return c[2]
  end, world.commands)
end

H.test("skips the push when origin has the head at the same commit", function()
  H.eq({ "pr" }, run())
  H.eq(1, world.created)
  H.eq(1, world.dropped) -- the new PR is not in the cached list
end)

H.test("pushes first when origin is behind, and the PR list is stale", function()
  H.eq({ "push", "pr" }, run({ remote_sha = "bbb" }))
  H.eq(2, world.dropped) -- after the push, and after the create
end)

H.test("does not push a branch that is only behind origin", function()
  H.eq({ "pr" }, run({ remote_sha = "bbb", behind = true }))
end)

H.test("pushes a branch origin does not have", function()
  H.eq({ "push", "pr" }, run({ remote_sha = false }))
end)

H.test("does not push a branch that only origin has", function()
  H.eq({ "pr" }, run({ local_sha = false }))
end)

H.test("is not misled by a longer branch ending in the same name", function()
  H.eq({ "pr" }, run({ namesake_sha = "bbb" }))
end)

H.test("creates nothing when the push fails", function()
  H.eq({ "push" }, run({ remote_sha = "bbb", push_ok = false }))
  H.eq(0, world.created)
end)

H.test("defaults come from the head, its last commit and origin's default branch", function()
  run()
  H.eq({ target = "feature", base = "develop", title = "My change" }, {
    target = world.defaults.target,
    base = world.defaults.base,
    title = world.defaults.title,
  })
end)

H.test("base is main when origin has no default, and empty when it is the head", function()
  run({ origin_ref = false })
  H.eq("main", world.defaults.base)
  run({ head = "develop" })
  H.eq("", world.defaults.base)
end)

H.test("empty optional fields are left out of gh pr create", function()
  run()
  H.eq({
    "gh",
    "pr",
    "create",
    "--base",
    "develop",
    "--head",
    "feature",
    "--title",
    "T",
    "--body",
    "B",
    "--assignee",
    "@me",
  }, world.commands[1])
end)

H.test("everything the form reads and does is in the repo it was opened in", function()
  run({ remote_sha = "bbb" })
  local root = require("config.cache").root()

  H.eq({ [root] = true }, world.dirs)
  H.eq({ "head " .. root, "branches " .. root, "branches " .. root, "reviewers " .. root }, world.asked)
end)

H.done()
