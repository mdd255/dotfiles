-- The cached docker lists. change.lua says what makes them stale.
local exec = require("config.utils.exec")
local cache = require("config.cache")
local parse_json_lines = require("config.utils.picker").parse_json_lines
local notify_opts = require("config.features.docker.utils").notify_opts

local M = {}

M.containers = cache.resource({
  name = "docker.containers",
  label = "containers",
  notify = notify_opts,
  ttl = 30000,
  key = function(f)
    return table.concat(f.args, "_")
  end,
  fetch = function(callback, _, f)
    local cmd = vim.list_extend({ "docker", "ps", "--format", "{{json .}}" }, f.args)

    exec.query(cmd, { parse = parse_json_lines }, callback)
  end,
})

M.images = cache.resource({
  name = "docker.images",
  label = "images",
  notify = notify_opts,
  ttl = 100000,
  fetch = function(callback)
    exec.query({ "docker", "images", "--format", "{{json .}}" }, { parse = parse_json_lines }, callback)
  end,
})

return M
