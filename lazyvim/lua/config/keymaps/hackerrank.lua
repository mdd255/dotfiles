---@diagnostic disable: undefined-global
local hackerrank = require("config.features.hackerrank")
local map = require("config.utils.keymap").map

hackerrank.command()

map({
  { "<Leader>ri", hackerrank.actions.login, { desc = "HackerRank login" } },
  { "<Leader>rp", hackerrank.actions.list, { desc = "HackerRank problems" } },
  { "<Leader>rr", hackerrank.actions.run, { desc = "HackerRank run tests" } },
  { "<Leader>rt", hackerrank.actions.test, { desc = "HackerRank custom input" } },
  { "<Leader>rs", hackerrank.actions.submit, { desc = "HackerRank submit" } },
  { "<Leader>rb", hackerrank.actions.browse, { desc = "HackerRank open in browser" } },
  { "<Leader>ra", hackerrank.actions.account, { desc = "HackerRank account" } },
  { "<Leader>rl", hackerrank.actions.language, { desc = "HackerRank switch language" } },
})
