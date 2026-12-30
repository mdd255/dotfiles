package.path = "tests/?.lua;" .. package.path
local H = require("helpers")

local git_user, login, pinned
local calls = {}

H.processes(function(argv, opts)
  if argv[1] == "git" and argv[2] == "config" then
    return git_user .. "\n"
  end

  if argv[2] == "api" and argv[3] == "user" then
    calls[#calls + 1] = { "whoami" }
    return login .. "\n"
  end

  if argv[2] == "auth" and argv[3] == "switch" then
    if pinned then
      return false
    end

    login = argv[5]
    return ""
  end

  calls[#calls + 1] = { argv = argv, cwd = opts.cwd, login = login }

  return argv[2] == "repo" and "me/app\n" or ""
end)

_G.Snacks = { notify = function() end }
package.loaded["snacks"] = {}

local cache = require("config.cache")
local repo_gh = require("config.features.git.repo_gh")

local clock = 0
cache.now = function()
  return clock
end

local function repo()
  local dir = vim.fn.tempname()
  vim.fn.mkdir(dir .. "/.git", "p")
  return vim.uv.fs_realpath(dir)
end

local here, elsewhere = repo(), repo()

local function reset(user, gh_login)
  git_user, login, calls, pinned = user, gh_login, {}, false
  clock = clock + 60 * 60 * 1000
  vim.cmd.cd(here)
end

local function ran(name)
  return vim.tbl_filter(function(call)
    return call.argv and call.argv[2] == name
  end, calls)
end

local function asked_who()
  return #vim.tbl_filter(function(call)
    return call[1] == "whoami"
  end, calls)
end

local function resource(name)
  local roots = {}
  local R = repo_gh.resource({
    name = name,
    label = name,
    ttl = 24 * 60 * 60 * 1000,
    fetch = function(callback, root)
      roots[#roots + 1] = { root = root, login = login }
      callback({})
    end,
  })

  return R, roots
end

H.test("reading switches to the repo account first", function()
  reset("work", "home")
  local things, roots = resource("read")

  things.get(function() end)
  H.flush()

  H.eq({ { root = here, login = "work" } }, roots)
end)

H.test("the account is not asked again straight away, but is later", function()
  reset("work", "work")
  local things = resource("again")

  things.get(function() end)
  H.flush()
  local first = asked_who()
  things.get(function() end)
  H.flush()
  H.eq(first, asked_who())

  clock = clock + 11000
  things.get(function() end)
  H.flush()
  H.eq(first + 1, asked_who())
end)

H.test("warming never switches, and fetches nothing under another account", function()
  reset("work", "home")
  local things, roots = resource("warm")

  things.warm()
  H.flush()

  H.eq("home", login)
  H.eq({}, roots)
end)

H.test("every collaborator is asked for", function()
  reset("work", "work")

  require("config.features.git.reviewers").collaborators.get(function() end)
  H.flush()

  assert(vim.tbl_contains(ran("api")[1].argv, "--paginate"), "only the first page")
end)

H.test("a change is refused when the repo account cannot be used", function()
  reset("work", "home")
  pinned = true
  local ran_action, refused = false, 0

  repo_gh.ensure(
    function()
      ran_action = true
    end,
    here,
    function()
      refused = refused + 1
    end
  )
  H.flush()

  H.eq({ false, 1 }, { ran_action, refused })
end)

H.test("only what runs through gh depends on the gh account", function()
  reset("work", "home")
  pinned = true
  local did = {}

  local function try(name, argv, reads_only)
    repo_gh.under_account(argv, reads_only, here, function()
      did[#did + 1] = name
    end, function()
      did[#did + 1] = name .. " refused"
    end)
    H.flush()
  end

  try("push", { "git", "push" }, false)
  try("merge", { "gh", "pr", "merge" }, false)
  try("checkout", { "gh", "pr", "checkout" }, true)

  H.eq({ "push", "merge refused", "checkout" }, did)
end)

H.test("gh data is read as JSON in the given repo", function()
  local exec = require("config.utils.exec")
  local query, got = exec.query, nil
  exec.query = function(argv, opts)
    got = { argv, opts.cwd, opts.parse }
  end

  repo_gh.json({ "pr", "list" }, here, function() end)
  exec.query = query

  H.eq({ { "gh", "pr", "list" }, here, "json" }, got)
end)

H.test("a read goes ahead when the repo account cannot be used", function()
  reset("work", "home")
  pinned = true

  repo_gh.run({ "gh", "pr", "view" }, here, {})
  H.flush()

  H.eq(1, #ran("pr"))
end)

H.test("commands and queries run in the given repo, under its account", function()
  reset("work", "home")
  vim.cmd.cd(elsewhere)

  repo_gh.run({ "gh", "run", "download" }, here, {})
  H.flush()
  repo_gh.query({ "gh", "api", "graphql" }, here, {}, function() end)
  H.flush()

  H.eq({ here, "work" }, { ran("run")[1].cwd, ran("run")[1].login })
  H.eq({ here, "work" }, { ran("api")[1].cwd, ran("api")[1].login })
end)

H.test("a terminal command runs in the given repo, under its account", function()
  reset("work", "home")
  local editor = require("config.utils.editor")
  local got
  local term_cmd = editor.term_cmd
  editor.term_cmd = function(argv, opts)
    got = { argv = argv, cwd = opts.cwd, pager = opts.pager, login = login }
  end

  repo_gh.terminal({ "gh", "run", "view" }, here, { pager = "less" })
  H.flush()
  editor.term_cmd = term_cmd

  H.eq({ argv = { "gh", "run", "view" }, cwd = here, pager = "less", login = "work" }, got)
end)

H.test("an automatic switch forgets which repos were trusted", function()
  reset("work", "work")
  local things = resource("trust")
  things.get(function() end)
  H.flush()

  git_user = "other"
  vim.cmd.cd(elsewhere)
  repo_gh.ensure(function() end)
  H.flush()

  git_user = "work"
  repo_gh.ensure(function() end, here)
  H.flush()

  H.eq("work", login)
end)

H.test("listed records carry the repo they were read from", function()
  reset("work", "work")
  local things = repo_gh.resource({
    name = "stamped",
    label = "stamped",
    ttl = 1000,
    fetch = function(callback)
      callback({ { n = 1 } })
    end,
  })
  local got

  things.get(function(data)
    got = data
  end)
  H.flush()

  H.eq(here, got[1].root)
end)

H.test("a refusal says the command was not run", function()
  reset("work", "home")
  pinned = true
  local said = {}
  Snacks.notify = function(msg)
    said[#said + 1] = msg
  end

  repo_gh.ensure(function() end, here)
  H.flush()
  repo_gh.read(function() end, here)
  H.flush()

  assert(said[1]:find("not run", 1, true), said[1])
  assert(not said[2]:find("not run", 1, true), said[2])
end)

H.done()
