-- Run from lazyvim/: nvim --headless -u NONE -l tests/pr_filter_spec.lua
-- closed PRs must be listable, or "Reopen" can never be used
package.path = "lua/?.lua;lua/?/init.lua;" .. package.path

local resources, filters, argv = {}, nil, nil
package.loaded.snacks = {}
package.loaded["config.cache"] = {
  resource = function(spec)
    resources[spec.name] = spec
    return { drop = function() end, get = function() end, is_cached = function() end }
  end,
  drop_account = function() end,
}
local utils = require("config.utils")
utils.cached_picker = function(spec)
  if spec.name == "PRs" then
    filters = spec.filters
  end
  return function() end
end
utils.system_async = function(cmd)
  argv = table.concat(cmd, " ")
  return function() end
end

require("config.features.git.gh")

local commands = {}
for _, filter in ipairs(filters) do
  resources["gh.prs"].fetch(function() end, "/r", filter)
  commands[filter.name] = argv
end

assert(commands.Closed, "no Closed filter")
assert(commands.Closed:find("--state all", 1, true) and commands.Closed:find("is:closed is:unmerged", 1, true))
assert(not commands["All open"]:find("--state", 1, true) and not commands["All open"]:find("--search", 1, true))

print("pr_filter_spec: ok")
