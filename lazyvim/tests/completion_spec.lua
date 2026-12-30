package.path = "tests/?.lua;" .. package.path
local H = require("helpers")
local completion = require("config.utils.completion")

H.test("a list segment typed after a comma and a space completes", function()
  local shown
  local menu = completion.new({
    show = function(_, _, _, matches)
      shown = vim.tbl_map(function(m)
        return m.word
      end, matches)
    end,
    select = function() end,
    close = function()
      shown = nil
    end,
  })

  menu.suggest(1, "alice, bo", 9, { "alice", "bob" }, { kind = "list" })

  H.eq({ "bob" }, shown)
  H.eq("alice, bob", (menu.step("alice, bo", 9, 0)))
end)

H.done()
