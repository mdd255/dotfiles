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

H.done()
