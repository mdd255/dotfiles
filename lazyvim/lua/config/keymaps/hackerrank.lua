---@diagnostic disable: undefined-global
local hackerrank = require("config.features.hackerrank")
local map = require("config.utils").map

hackerrank.command()

map({
  { "<Leader>Hi", hackerrank.actions.login, { desc = "HackerRank login" } },
  { "<Leader>Hl", hackerrank.actions.list, { desc = "HackerRank problems" } },
  { "<Leader>Hr", hackerrank.actions.run, { desc = "HackerRank run tests" } },
  { "<Leader>Hs", hackerrank.actions.submit, { desc = "HackerRank submit" } },
  { "<Leader>Ha", hackerrank.actions.account, { desc = "HackerRank account" } },
  {
    "<Leader>HL",
    function()
      require("config.features.hackerrank.problem").switch_language()
    end,
    { desc = "HackerRank switch language" },
  },
})
