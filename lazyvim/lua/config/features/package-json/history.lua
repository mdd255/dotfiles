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

local function get_history(key)
  return load_history()[key] or {}
end

local function add_to_history(key, args)
  if args == "" then
    return
  end

  local h = load_history()
  h[key] = h[key] or {}

  packages_logic.push_history(h[key], args, MAX_HISTORY)

  save_history(h)
end

local function add_to_script_order(root, script)
  add_to_history(root .. "|__script_order__", script)
end

local function get_script_order(root)
  return get_history(root .. "|__script_order__")
end

local function record_run(root, script, args)
  local h = load_history()
  packages_logic.record_run(h, root, script, args)
  save_history(h)
end

M.load_history = load_history
M.get_history = get_history
M.add_to_history = add_to_history
M.add_to_script_order = add_to_script_order
M.get_script_order = get_script_order
M.record_run = record_run

return M
