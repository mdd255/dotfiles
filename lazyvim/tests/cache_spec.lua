package.path = "tests/?.lua;" .. package.path
local H = require("helpers")

local said = {}
vim.notify = function(msg)
  said[#said + 1] = msg
end

local cache = require("config.cache")

local function resource(name, fetch)
  said = {}
  return cache.resource({ name = name, label = name, ttl = 60000, fetch = fetch })
end

local function complaints()
  return vim.tbl_filter(function(msg)
    return not msg:find("^Loading")
  end, said)
end

local function failing(callback)
  callback(nil, "boom")
end

H.test("a failed fetch is reported once, whoever asked", function()
  local things = resource("things", failing)

  things.load(function() end)
  H.flush()
  H.eq({ "Failed to get things: boom" }, complaints())

  local others = resource("others", failing)
  others.get(function() end)
  H.flush()
  H.eq({ "Failed to get others: boom" }, complaints())
end)

H.test("asking again while the failure is remembered says so", function()
  local again = resource("again", failing)

  again.get(function() end)
  H.flush()
  said = {}
  again.load(function() end)
  H.flush()
  H.eq({ "No again (fetch failed, retry in up to 60s): boom" }, complaints())
end)

H.test("a fetcher that throws does not leave the entry stuck", function()
  local answers = 0
  local broken = resource("broken", function()
    error("kaput")
  end)

  for _ = 1, 2 do
    broken.get(function(data)
      H.eq(nil, data)
      answers = answers + 1
    end)
    H.flush()
  end

  H.eq(2, answers)
  assert(complaints()[1]:find("kaput"), vim.inspect(said))
end)

H.test("dropping a named repo forgets that one, wherever Neovim is", function()
  local fetches = 0
  local scoped = cache.resource({
    name = "scoped",
    ttl = 60000,
    repo = true,
    fetch = function(callback)
      fetches = fetches + 1
      callback({})
    end,
  })

  local function get()
    scoped.get(function() end, nil, "/repo/a")
    H.flush()
  end

  get()
  scoped.drop("/repo/a")
  get()
  H.eq(2, fetches)
end)

H.test("a repo's data is not refetched under an account switched to mid-fetch", function()
  local fetches, got = 0, nil
  said = {}
  local listing = cache.resource({
    name = "listing",
    label = "listing",
    ttl = 60000,
    repo = true,
    account = true,
    fetch = function()
      fetches = fetches + 1
    end,
  })

  listing.get(function(data, err)
    got = { data = data, err = err }
  end, nil, "/repo/a")
  cache.drop_account()
  H.flush()

  H.eq(1, fetches)
  H.eq({ err = "the gh account changed" }, got)
  H.eq({ "Failed to get listing: the gh account changed" }, complaints())
end)

H.test("data about the account itself is fetched again after a switch", function()
  local fetches = 0
  local login = cache.resource({
    name = "login",
    ttl = 60000,
    account = true,
    fetch = function()
      fetches = fetches + 1
    end,
  })

  login.get(function() end)
  cache.drop_account()

  H.eq(2, fetches)
end)

H.done()
