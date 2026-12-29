-- Run from lazyvim/: nvim --headless -u NONE -l tests/cache_spec.lua
package.path = "lua/?.lua;" .. package.path

local cache = require("config.cache")
local clock = 0
cache.now = function()
  return clock
end

local function flush()
  vim.wait(20)
end

-- fake fetcher: records each call so the test decides when and what it returns
local function fake(spec)
  local calls = {}
  spec.ttl = spec.ttl or 1000
  spec.fetch = function(callback, root, variant)
    table.insert(calls, { done = callback, root = root, variant = variant })
  end
  return cache.resource(spec), calls
end

local function read(resource, variant)
  local out = {}
  resource.get(function(data)
    out.data = data
  end, variant)
  return out
end

local function repo()
  local dir = vim.fn.tempname()
  vim.fn.mkdir(dir .. "/.git", "p")
  vim.fn.mkdir(dir .. "/sub", "p")
  return vim.uv.fs_realpath(dir)
end

local a, b = repo(), repo()

-- repo scope: one entry per git root, shared by subdirectories
do
  local r, calls = fake({ name = "scoped", repo = true })
  vim.fn.chdir(a)
  read(r)
  calls[1].done("A")
  vim.fn.chdir(a .. "/sub")
  local sub = read(r)
  flush()
  assert(sub.data == "A" and #calls == 1, "subdirectory must reuse the repo entry")
  assert(calls[1].root == a, "fetcher must receive the git root")

  vim.fn.chdir(b)
  assert(not r.is_cached(), "another repo must not see this entry")
  read(r)
  assert(#calls == 2 and calls[2].root == b)
end

-- TTL, and failed fetches remembered only briefly
do
  local r, calls = fake({ name = "ttl" })
  clock = 0
  read(r)
  calls[1].done(nil)
  flush()
  read(r)
  assert(#calls == 1, "failure must be negatively cached")
  clock = 61 * 1000
  read(r)
  assert(#calls == 2, "failure must expire")
  calls[2].done("ok")
  clock = clock + 1001
  read(r)
  assert(#calls == 3, "data must expire after ttl")
end

-- drop mid-fetch: the waiter gets the fresh result, the stale one is ignored
do
  local r, calls = fake({ name = "inflight", repo = true })
  vim.fn.chdir(a)
  local out = read(r)
  r.drop()
  assert(#calls == 2 and calls[2].root == a)
  calls[1].done("stale")
  calls[2].done("fresh")
  flush()
  assert(out.data == "fresh", "got " .. tostring(out.data))
end

-- account switch: every repo's account data goes, nothing is refetched eagerly
do
  local r, calls = fake({ name = "acct", repo = true, account = true })
  local plain, plain_calls = fake({ name = "plain" })
  vim.fn.chdir(a)
  read(r)
  calls[1].done("A")
  vim.fn.chdir(b)
  read(r)
  calls[2].done("B")
  read(plain)
  plain_calls[1].done("P")

  cache.drop_account()
  flush()
  assert(#calls == 2, "drop must not fetch")
  assert(not r.is_cached() and plain.is_cached())
  vim.fn.chdir(a)
  assert(not r.is_cached())
end

-- variants are separate entries, dropped together
do
  local r, calls = fake({
    name = "variants",
    key = function(v)
      return v
    end,
  })
  read(r, "open")
  read(r, "closed")
  calls[1].done(1)
  calls[2].done(2)
  assert(r.is_cached("open") and r.is_cached("closed"))
  r.drop()
  assert(not r.is_cached("open") and not r.is_cached("closed"))
end

print("cache_spec: ok")
