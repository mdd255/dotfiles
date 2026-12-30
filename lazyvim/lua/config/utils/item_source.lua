-- What a form field offers to complete with (its item source). A function source is asked once,
-- and again only when a field it depends on changes. Everyone who asked while it was loading is
-- answered.
local M = {}

--- A cached resource as a function source. A failed load stays nil, not an empty list.
---@param resource CacheResource
---@param to_items? fun(data: any): table[]
---@return fun(cb: fun(items: table[]?))
function M.cached(resource, to_items, variant, root)
  return function(cb)
    resource.get(function(data)
      if data and to_items then
        data = to_items(data)
      end

      cb(data)
    end, variant, root)
  end
end

--- The distinct values of `field` among a resource's records, sorted.
---@param resource CacheResource
function M.distinct(resource, field, variant)
  return M.cached(resource, function(records)
    local seen = {}

    for _, record in ipairs(records) do
      seen[record[field] or ""] = true
    end

    seen[""] = nil
    local out = vim.tbl_keys(seen)
    table.sort(out)

    return out
  end, variant)
end

--- `data` holds the form's values. `on_items(items, failed)` is called at once when the items are
--- known, else when they arrive, with what the newest question answered. A later ask by the same
--- `who` replaces its earlier one; others keep waiting. `failed`: the source answered nil, so
--- `items` is empty without saying that there is nothing to choose.
---@return fun(field: table, data: table, on_items: fun(items: table, failed: boolean), who?: string)
function M.new()
  -- field -> the newest question to its function `items`: { key, list, failed }, `list` is nil
  -- while in flight
  local sources = {}
  -- field -> who -> on_items, of those not answered yet
  local waiting = {}

  local function answer(field, source)
    local askers = waiting[field] or {}
    waiting[field] = nil

    for _, on_items in pairs(askers) do
      on_items(source.list, source.failed)
    end
  end

  return function(field, data, on_items, who)
    if type(field.items) ~= "function" then
      return on_items(field.items, false)
    end

    local key = table.concat(
      vim.tbl_map(function(k)
        return data[k]
      end, field.depends or {}),
      "\0"
    )

    local source = sources[field]
    local fresh = not source or source.key ~= key

    if not fresh and source.list then
      return on_items(source.list, source.failed)
    end

    waiting[field] = waiting[field] or {}
    waiting[field][who or "caller"] = on_items

    if not fresh then
      return
    end

    source = { key = key }
    sources[field] = source

    field.items(
      vim.schedule_wrap(function(list)
        source.list, source.failed = list or {}, list == nil

        -- an answer to a question that has since changed is stale
        if sources[field] == source then
          answer(field, source)
        end
      end),
      data
    )
  end
end

return M
