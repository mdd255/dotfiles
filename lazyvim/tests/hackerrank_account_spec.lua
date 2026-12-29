-- Run from lazyvim/: nvim --headless -u NONE -l tests/hackerrank_account_spec.lua
package.path = "lua/?.lua;lua/?/init.lua;" .. package.path

local account = require("config.features.hackerrank.account")

local function fixture(name)
  local file = table.concat(vim.fn.readfile("tests/fixtures/hackerrank/account_" .. name .. ".json"), "\n")
  return vim.json.decode(file, { luanil = { object = true, array = true } })
end

local data = {
  profile = fixture("profile"),
  badges = fixture("badges"),
  tracks = fixture("scores"),
  recent = fixture("recent"),
  submissions = fixture("submissions"),
}
local text = table.concat(account.lines(data), "\n")

assert(text:find("sampleuser", 1, true))
for _, badge in ipairs(data.badges.models) do
  assert(text:find(badge.badge_name, 1, true))
end
for _, track in ipairs(data.tracks) do
  -- a track never practised says nothing
  if track.practice.score > 0 then
    assert(text:find(track.name, 1, true) and text:find(tostring(track.practice.rank), 1, true))
  else
    assert(not text:find(track.name, 1, true))
  end
end
for _, challenge in ipairs(data.recent.models) do
  assert(text:find(challenge.name, 1, true))
end
assert(text:find("Accepted", 1, true))
assert(#account.lines({}) > 0)
