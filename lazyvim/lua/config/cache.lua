-- Async TTL cache. Each resource declares once what its data depends on:
--   repo:    one entry per git root; the fetcher is handed that root and must run there
--   account: dropped by drop_account() when the active gh account changes
-- Dropping never starts a fetch on its own, only for callers already waiting; after an account
-- switch those waiting for a repo's data are told it failed instead.
-- A fetcher answers nil for failure only; an empty result is data. A cause given as the second
-- argument is reported here, once; a fetcher that gives none has reported it itself.
-- `load` is `get` for something the user is waiting on: it says so, and says when there is nothing.
local M = {}

local uv = vim.uv or vim.loop
local NEGATIVE_TTL_MS = 60 * 1000
local _cache = {}

-- replaced by tests
function M.now()
  return uv.now()
end

function M.root()
  local cwd = vim.fn.getcwd()
  return vim.fs.root(cwd, ".git") or cwd
end

local function report(spec, err)
  vim.notify("Failed to get " .. (spec.label or spec.name) .. ": " .. err, vim.log.levels.ERROR, spec.notify)
end

local function fetch(id)
  local entry = _cache[id]
  entry.inflight = true

  local function done(data, err)
    -- an entry dropped mid-fetch has been replaced: the stale result is discarded
    if _cache[id] ~= entry then
      return
    end

    local waiters = entry.waiters
    entry.data, entry.err, entry.ts, entry.inflight, entry.waiters = data, err, M.now(), false, {}

    if data == nil and err then
      report(entry.resource, err)
    end

    for _, waiter in ipairs(waiters) do
      vim.schedule(function()
        waiter(data, err)
      end)
    end
  end

  local ok, thrown = pcall(entry.resource.fetch, done, entry.root, entry.variant)

  -- without an answer the entry would stay in flight, and silent, until restart
  if not ok and entry.inflight then
    done(nil, tostring(thrown))
  end
end

---@param abandon? fun(spec: table): string? why a fetch being waited on must not be restarted
local function drop_where(matches, abandon)
  local ids = {}

  -- collect first: restarting a fetch writes to _cache
  for id, entry in pairs(_cache) do
    if matches(entry) then
      table.insert(ids, id)
    end
  end

  for _, id in ipairs(ids) do
    local old = _cache[id]
    _cache[id] = nil

    local waiting = old.inflight and #old.waiters > 0
    local why = waiting and abandon and abandon(old.resource)

    if why then
      report(old.resource, why)

      for _, waiter in ipairs(old.waiters) do
        vim.schedule(function()
          waiter(nil, why)
        end)
      end
    elseif waiting then
      _cache[id] = { resource = old.resource, root = old.root, variant = old.variant, waiters = old.waiters }
      fetch(id)
    end
  end
end

---@class CacheResource
---@field get fun(callback: fun(data: any, err?: string), variant?: any, root?: string)
---@field load fun(callback: fun(data: any), variant?: any, on_fail?: fun(), root?: string) `callback` only gets data
---@field peek fun(variant?: any): any fresh data or nil, never fetches
---@field drop fun(root?: string) forget every variant (of that repo or the current one, if repo scoped)

---@param spec { name: string, label?: string, notify?: table, ttl: integer, repo?: boolean, account?: boolean, key?: fun(variant: any): string, fetch: fun(callback: fun(data: any, err?: string), root?: string, variant?: any) }
---@return CacheResource
function M.resource(spec)
  local R = {}

  local function locate(variant, root)
    if spec.repo then
      assert(root, spec.name .. ": no repo given")
    else
      root = nil
    end

    local key = spec.key and spec.key(variant) or ""
    return table.concat({ spec.name, root or "", key }, "\n"), root
  end

  function R.get(callback, variant, root)
    local id
    id, root = locate(variant, root)
    local entry = _cache[id]

    if entry and entry.inflight then
      table.insert(entry.waiters, callback)
      return
    end

    if entry then
      -- failed fetches are remembered briefly so they are not retried on every call
      local ttl = entry.data == nil and NEGATIVE_TTL_MS or spec.ttl

      if M.now() - entry.ts < ttl then
        vim.schedule(function()
          callback(entry.data, entry.err)
        end)
        return
      end
    end

    _cache[id] = { resource = spec, root = root, variant = variant, waiters = { callback } }
    fetch(id)
  end

  function R.peek(variant, root)
    local entry = _cache[(locate(variant, root))]

    if entry and entry.data ~= nil and M.now() - entry.ts < spec.ttl then
      return entry.data
    end
  end

  function R.load(callback, variant, on_fail, root)
    if R.peek(variant, root) == nil then
      vim.notify("Loading " .. spec.label .. "...", vim.log.levels.INFO, spec.notify)
    end

    -- a failure from before this call is not reported again by the fetch, so say it here
    local entry = _cache[(locate(variant, root))]
    local remembered = entry and not entry.inflight and entry.data == nil and M.now() - entry.ts < NEGATIVE_TTL_MS

    R.get(function(data, err)
      if data == nil then
        if remembered or not err then
          local msg = "No " .. spec.label .. " (fetch failed, retry in up to 60s)"
          vim.notify(msg .. (err and (": " .. err) or ""), vim.log.levels.WARN, spec.notify)
        end

        if on_fail then
          on_fail()
        end

        return
      end

      callback(data)
    end, variant, root)
  end

  function R.drop(root)
    root = spec.repo and (root or M.root()) or nil

    drop_where(function(entry)
      return entry.resource == spec and entry.root == root
    end)
  end

  return R
end

function M.drop_account()
  drop_where(function(entry)
    return entry.resource.account == true
  end, function(spec)
    -- a restart would read the repo's data as whoever was switched to
    return spec.repo and "the gh account changed" or nil
  end)
end

return M
