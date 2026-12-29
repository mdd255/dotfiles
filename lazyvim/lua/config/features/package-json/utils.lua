local M = {}

function M.run_cmd(pm, script, args)
  if args ~= "" then
    local s = vim.fn.shellescape(script)
    local base = pm == "npm" and ("npm run " .. s) or pm == "yarn" and ("yarn " .. s) or ("pnpm run " .. s)
    -- pnpm hands a literal "--" on to the script, npm needs it
    local separator = pm == "pnpm" and " " or " -- "
    return { "sh", "-c", base .. separator .. args }
  end

  return pm == "npm" and { "npm", "run", script } or pm == "yarn" and { "yarn", script } or { "pnpm", "run", script }
end

function M.mutate_cmd(pm, action, names)
  local map = {
    npm = { uninstall = { "npm", "uninstall" }, update = { "npm", "update" } },
    yarn = { uninstall = { "yarn", "remove" }, update = { "yarn", "upgrade" } },
    pnpm = { uninstall = { "pnpm", "remove" }, update = { "pnpm", "update" } },
  }
  return vim.list_extend(vim.deepcopy(map[pm][action]), names)
end

function M.run_label(script, args)
  return script .. (args ~= "" and (" -- " .. args) or "")
end

--- What to show for a running command: the label, else the shell line, else the argv.
function M.describe(cmd, label)
  return label or (cmd[1] == "sh" and cmd[2] == "-c" and cmd[3]) or table.concat(cmd, " ")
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

--- Move `entry` to the front of `list`, without duplicates, keeping at most `max`.
function M.push_history(list, entry, max)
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

---Remember a whole run, empty args included.
function M.record_run(history, root, script, args)
  history[root .. "|__last_run__"] = { script, args }
end

---The last run's script and args, or nil when nothing was run.
---History written before runs were recorded falls back to the script order.
function M.last_run(history, root)
  local run = history[root .. "|__last_run__"]

  if run then
    return run[1], run[2]
  end

  local script = (history[root .. "|__script_order__"] or {})[1]

  if script then
    return script, (history[root .. "|" .. script] or {})[1] or ""
  end
end

return M
