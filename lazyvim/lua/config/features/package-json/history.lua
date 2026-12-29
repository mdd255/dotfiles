-- Persisted args history, script order and last run.

local packages_logic = require("config.features.package-json.utils")
local read_json = require("config.features.package-json.project").read_json

local M = {}

local HISTORY_FILE = vim.fn.stdpath("data") .. "/pkgjson_args_history.json"
local MAX_HISTORY = 20

local function load_history()
  return read_json(HISTORY_FILE) or {}
end

local function save_history(h)
  local f = io.open(HISTORY_FILE, "w")

  if f then
    f:write(vim.json.encode(h))
    f:close()
  end
end

local function script_key(root, script)
  return root .. "|" .. script
end

local function order_key(root)
  return root .. "|__script_order__"
end

local function last_key(root)
  return root .. "|__last_run__"
end

--- Remember a run: the script moves to the front, non-empty args join its history.
function M.record(root, script, args)
  local h = load_history()

  if args ~= "" then
    local key = script_key(root, script)
    h[key] = h[key] or {}
    packages_logic.push_history(h[key], args, MAX_HISTORY)
  end

  h[order_key(root)] = h[order_key(root)] or {}
  packages_logic.push_history(h[order_key(root)], script, MAX_HISTORY)
  h[last_key(root)] = { script, args }

  save_history(h)
end

---Scripts of the project, most recently run first.
function M.script_order(root)
  return load_history()[order_key(root)] or {}
end

---Args the script was run with, most recent first.
function M.past_args(root, script)
  return load_history()[script_key(root, script)] or {}
end

---The last run's script and args, or nil when nothing was run.
---History written before runs were recorded falls back to the script order.
function M.last_run(root)
  local h = load_history()
  local run = h[last_key(root)]

  if run then
    return run[1], run[2]
  end

  local script = (h[order_key(root)] or {})[1]

  if script then
    return script, (h[script_key(root, script)] or {})[1] or ""
  end
end

return M
