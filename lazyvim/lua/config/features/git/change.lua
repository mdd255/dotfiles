-- Every git or gh command that changes the repo goes through here: the kind says what it makes stale.
local mutation = require("config.utils.mutation")
local shared = require("config.features.git.utils")
local prs = require("config.features.git.prs")

local STALE = {
  remote = prs.drop, -- what GitHub shows has changed
  ["local"] = function() end, -- only the checkout, the index, the tree or local history
}

---@param kind "remote"|"local"
---@param cmd string[]
---@param words table as for mutation.mutator, plus `after`: run on success, once nothing stale is left
return function(kind, cmd, words)
  local drop = assert(STALE[kind], "unknown kind of change: " .. tostring(kind))

  mutation.mutator(shared.notify_opts, function()
    drop()

    if words.after then
      words.after()
    end
  end)(cmd, words)
end
