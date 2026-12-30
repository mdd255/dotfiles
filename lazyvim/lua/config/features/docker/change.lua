-- Changes to docker go through here: the kind says which lists are stale.
local changes = require("config.utils.change")
local resources = require("config.features.docker.resources")
local notify_opts = require("config.features.docker.utils").notify_opts

local M = changes.new(notify_opts, {
  containers = { resources.containers },
  images = { resources.images },
  both = { resources.containers, resources.images },
})

--- How item actions on a docker list are done.
---@param kind string what a change of these items makes stale, unless the action says otherwise
---@param reopen fun()
function M.actions(kind, reopen)
  return {
    kind = kind,
    reopen = reopen,
    notify = notify_opts,
    change = M.each,
    terminal = function(argv, opts, stale)
      if stale then
        M.terminal(stale, argv)
      else
        require("config.utils.editor").term_cmd(argv, opts)
      end
    end,
  }
end

return M
