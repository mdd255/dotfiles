-- Run from lazyvim/: nvim --headless -u NONE -l tests/dispatch_spec.lua
-- workflow dispatch must check the gh account before it asks GitHub for anything
package.path = "lua/?.lua;lua/?/init.lua;" .. package.path

local ran, checked = {}, nil
require("config.utils.exec").run = function(cmd)
  table.insert(ran, table.concat(cmd, " "))
end
package.loaded.snacks = {}
package.loaded["config.features.git.account"] = {
  ensure_gh_account = function(callback)
    checked = callback
  end,
}
vim.notify = function() end

require("config.features.git.actions").gh_workflow_dispatch()
assert(checked, "account not checked")
assert(#ran == 0, "ran before the account check: " .. vim.inspect(ran))

checked()
assert(ran[1] and ran[1]:find("gh workflow list", 1, true), vim.inspect(ran))

print("dispatch_spec: ok")
