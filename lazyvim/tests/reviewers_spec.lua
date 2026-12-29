-- Run from lazyvim/: nvim --headless -u NONE -l tests/reviewers_spec.lua
-- Enter without <Tab> picks the highlighted reviewer
package.path = "lua/?.lua;lua/?/init.lua;" .. package.path

local opened, got
package.loaded.snacks = {
  picker = {
    pick = function(opts)
      opened = opts
    end,
  },
}
package.loaded["config.cache"] = {
  resource = function()
    return {
      drop = function() end,
      is_cached = function()
        return true
      end,
      get = function(callback)
        callback({ { text = "ann" }, { text = "bob" } })
      end,
    }
  end,
}

local selected = {}
local picker = {
  close = function() end,
  selected = function()
    return selected
  end,
  current = function()
    return { text = "ann" }
  end,
}
local function confirm()
  got = nil
  opened.confirm(picker)
  vim.wait(20)
end

require("config.features.git.reviewers").select("t", function(reviewers)
  got = reviewers
end)

confirm()
assert(got == "ann", "highlighted reviewer, got " .. vim.inspect(got))

selected = { { text = "ann" }, { text = "bob" } }
confirm()
assert(got == "ann,bob", vim.inspect(got))

print("reviewers_spec: ok")
