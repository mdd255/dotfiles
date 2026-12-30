-- Persisted args history, script order and last run. Storage for script_run.lua only.

local M = {}

local HISTORY_FILE = vim.fn.stdpath("data") .. "/pkgjson_args_history.json"
local MAX_HISTORY = 20

local function load_history()
  local f = io.open(HISTORY_FILE, "r")

  if not f then
    return {}
  end

  local content = f:read("*a")
  f:close()

  -- a damaged file only loses the history
  local ok, data = pcall(vim.json.decode, content)

  return ok and type(data) == "table" and data or {}
end

local function save_history(h)
  local f = io.open(HISTORY_FILE, "w")

  if f then
    f:write(vim.json.encode(h))
    f:close()
  end
end

--- Move `entry` to the front of `list`, without duplicates, keeping at most `max`.
local function push_history(list, entry, max)
  for i, v in ipairs(list) do
    if v == entry then
      table.remove(list, i)
      break
    end
  end

  table.insert(list, 1, entry)

  while #list > max do
    table.remove(list)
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
    push_history(h[key], args, MAX_HISTORY)
  end

  h[order_key(root)] = h[order_key(root)] or {}
  push_history(h[order_key(root)], script, MAX_HISTORY)
  h[last_key(root)] = { script, args }

  save_history(h)
end

--- Most recently run scripts first, the rest alphabetically.
---@param items { name: string }[] sorted in place
---@param order string[]
function M.sort_scripts(items, order)
  local rank = {}

  for i, name in ipairs(order) do
    rank[name] = i
  end

  table.sort(items, function(a, b)
    local ra, rb = rank[a.name], rank[b.name]

    if ra and rb then
      return ra < rb
    end

    if ra then
      return true
    end

    if rb then
      return false
    end

    return a.name < b.name
  end)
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
