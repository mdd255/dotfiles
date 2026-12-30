-- Changes to docker go through here: the kind says which lists are stale.
local changes = require("config.utils.change")
local resources = require("config.features.docker.resources")
local notify_opts = require("config.features.docker.utils").notify_opts

return changes.new(notify_opts, {
  containers = { resources.containers },
  images = { resources.images },
  both = { resources.containers, resources.images },
})
