package.path = "tests/?.lua;" .. package.path
local H = require("helpers")

local state = vim.fn.tempname()
vim.fn.mkdir(state, "p")
vim.fn.stdpath = function()
  return state
end

_G.Snacks = { notifier = { notify = function() end } }

local updates, finish, broken = 0, nil, false
package.loaded["lazy"] = {
  update = function()
    assert(not broken, "no network")
    updates = updates + 1
    return {
      wait = function(_, callback)
        finish = callback
      end,
    }
  end,
}
package.loaded["lazy.core.config"] = { plugins = {} }
package.loaded["lazy.core.plugin"] = {}
package.loaded["mason-registry"] = {
  refresh = function(callback)
    callback()
  end,
  get_installed_packages = function()
    return {}
  end,
}

local updater = require("config.features.updater")

local function exists(name)
  return vim.uv.fs_stat(state .. "/" .. name) ~= nil
end

H.test("one update at a time, and it counts for the day", function()
  updater.update_all()
  updater.update_all()
  H.flush()

  H.eq(1, updates)
  H.eq(true, exists("auto-update.lock"))
  H.eq(true, exists("auto-update.stamp"))

  finish()
  H.flush()
  H.eq(false, exists("auto-update.lock"))
end)

H.test("an update that fails to start gives the lock back", function()
  broken = true
  updater.update_all()
  H.eq(false, exists("auto-update.lock"))
end)

--- What the daily schedule does when its first check comes up.
local function daily_check()
  local defer, check = vim.defer_fn, nil
  vim.defer_fn = function(fn)
    check = fn
  end
  updater.schedule_daily()
  vim.defer_fn = defer
  check()
  H.flush()
end

local function file(name, content)
  vim.fn.writefile({ content }, state .. "/" .. name)
end

H.test("the daily run waits a day after the last update", function()
  broken, updates = false, 0
  file("auto-update.stamp", tostring(os.time() - 60))
  daily_check()
  H.eq(0, updates)

  file("auto-update.stamp", tostring(os.time() - 25 * 60 * 60))
  daily_check()
  H.eq(1, updates)
  finish()
  H.flush()
end)

H.test("a lock left by a crashed instance is taken over", function()
  updates = 0
  file("auto-update.lock", "")
  local old = os.time() - 2 * 60 * 60
  vim.uv.fs_utime(state .. "/auto-update.lock", old, old)

  updater.update_all()
  H.eq(1, updates)
  finish()
  H.flush()
  H.eq(false, exists("auto-update.lock"))
end)

H.done()
