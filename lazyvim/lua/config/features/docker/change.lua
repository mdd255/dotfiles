-- The cached docker lists and what makes them stale: changes to docker go through here.
local changes = require("config.utils.change")
local exec = require("config.utils.exec")
local cache = require("config.cache")

local notify_opts = { title = " Docker" }

local containers = cache.resource({
  name = "docker.containers",
  label = "containers",
  notify = notify_opts,
  ttl = 30000,
  key = function(f)
    return table.concat(f.args, "_")
  end,
  fetch = function(callback, _, f)
    local cmd = vim.list_extend({ "docker", "ps", "--format", "{{json .}}" }, f.args)

    exec.query(cmd, { parse = "json_lines" }, callback)
  end,
})

local images = cache.resource({
  name = "docker.images",
  label = "images",
  notify = notify_opts,
  ttl = 100000,
  fetch = function(callback)
    exec.query({ "docker", "images", "--format", "{{json .}}" }, { parse = "json_lines" }, callback)
  end,
})

local M = changes.new(notify_opts, {
  containers = { containers },
  images = { images },
  both = { containers, images },
})

M.containers = containers
M.images = images
M.notify_opts = notify_opts

--- How item actions on a docker list are done.
---@param kind string what a change of these items makes stale, unless the action says otherwise
---@param reopen fun()
function M.actions(kind, reopen)
  return {
    kind = kind,
    reopen = reopen,
    notify = notify_opts,
    change = M.each,
    terminal = M.terminal,
  }
end

return M
