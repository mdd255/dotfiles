-- Changes to docker go through here: the kind says which lists are stale.
local mutation = require("config.utils.mutation")
local editor = require("config.utils.editor")
local resources = require("config.features.docker.resources")
local notify_opts = require("config.features.docker.utils").notify_opts

local STALE = {
  containers = { resources.containers },
  images = { resources.images },
  both = { resources.containers, resources.images },
}

local M = {}

--- What to call once a change of this kind has happened.
---@param kind "containers"|"images"|"both"
---@param reopen? fun() opens the picker to show next
---@return fun()
function M.changed(kind, reopen)
  local stale = assert(STALE[kind], "unknown kind of change: " .. tostring(kind))

  return function()
    for _, resource in ipairs(stale) do
      resource.drop()
    end

    if reopen then
      reopen()
    end
  end
end

---@param kind "containers"|"images"|"both"
---@param cmd string[]
---@param words table as for mutation.mutator, plus `reopen`
function M.run(kind, cmd, words)
  mutation.mutator(notify_opts, M.changed(kind, words.reopen))(cmd, words)
end

--- Run in a terminal. The lists are stale once the job exits, however it went.
---@param kind "containers"|"images"|"both"
---@param cmd string[]
function M.terminal(kind, cmd)
  editor.term_cmd(cmd, { on_exit = M.changed(kind) })
end

return M
