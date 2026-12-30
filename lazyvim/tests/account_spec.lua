package.path = "tests/?.lua;" .. package.path
local H = require("helpers")

local git_user, login
H.processes(function(argv)
  return (argv[1] == "git" and git_user or login) .. "\n"
end)
package.loaded["config.features.git.context"] = { notify_opts = {} }
local notices = {}
_G.Snacks = {
  notify = function(message)
    notices[#notices + 1] = message
  end,
}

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
  account.for_read(function()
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

H.test("under another account a read goes ahead and a write is refused", function()
  git_user, login = "me", "other"
  H.processes(function(argv)
    if argv[2] == "auth" and argv[3] == "switch" then
      return false
    end
    return (argv[1] == "git" and git_user or login) .. "\n"
  end)
  clock = clock + 11000
  local did = {}
  local function note(text)
    return function()
      did[#did + 1] = text
    end
  end

  account.for_read(note("read"))
  H.flush()
  account.for_write(note("write"))
  H.flush()
  account.for_write(note("write"), nil, note("refused"))
  H.flush()

  H.eq({ "read", "refused" }, did)
end)

H.done()
