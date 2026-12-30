package.path = "tests/?.lua;" .. package.path
local H = require("helpers")

local git_user, login
H.processes(function(argv)
  return (argv[1] == "git" and git_user or login) .. "\n"
end)
package.loaded["config.features.git.context"] = { notify_opts = {} }
_G.Snacks = { notify = function() end }

local cache = require("config.cache")
local account = require("config.features.git.account")

local clock = 0
cache.now = function()
  return clock
end

local fetches = 0
local prs = cache.resource({
  name = "prs",
  label = "PRs",
  ttl = 60000,
  account = true,
  fetch = function(callback)
    fetches = fetches + 1
    callback({})
  end,
})

local function open_prs()
  account.ensure_gh_account(function()
    prs.get(function() end)
  end)
  H.flush()
end

H.test("data fetched under a login is kept while gh stays on it", function()
  git_user, login = "me", "me"
  open_prs()
  open_prs()
  H.eq(1, fetches)
end)

H.test("data is dropped when gh was switched outside Neovim", function()
  clock = clock + 11000 -- past the moment a matched account is trusted for
  git_user, login = "work", "work"
  open_prs()
  H.eq(2, fetches)
end)

H.done()
