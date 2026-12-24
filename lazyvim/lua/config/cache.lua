-- Async TTL cache. Each resource declares once what its data depends on:
--   repo:    one entry per git root; the fetcher is handed that root and must run there
--   account: dropped by drop_account() when the active gh account changes
-- Dropping never starts a fetch on its own, only for callers already waiting.
local M = {}

local uv = vim.uv or vim.loop
local NEGATIVE_TTL_MS = 60 * 1000
local _cache = {}

-- replaced by tests
function M.now()
  return uv.now()
end

local function current_root()
  local cwd = vim.fn.getcwd()
  return vim.fs.root(cwd, ".git") or cwd
end

local function fetch(id)
  local entry = _cache[id]
  entry.inflight = true

  entry.resource.fetch(function(data)
    -- an entry dropped mid-fetch has been replaced: the stale result is discarded
    if _cache[id] ~= entry then
      return
    end

    local waiters = entry.waiters
    entry.data, entry.ts, entry.inflight, entry.waiters = data, M.now(), false, {}

    for _, waiter in ipairs(waiters) do
      vim.schedule(function()
        waiter(data)
      end)
    end
  end, entry.root, entry.variant)
end

local function drop_where(matches)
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

    if old.inflight and #old.waiters > 0 then
      _cache[id] = { resource = old.resource, root = old.root, variant = old.variant, waiters = old.waiters }
      fetch(id)
    end
  end
end

---@class CacheResource
---@field get fun(callback: fun(data: any), variant?: any, root?: string)
---@field is_cached fun(variant?: any): boolean
---@field drop fun() forget every variant (of the current repo, if repo scoped)

---@param spec { name: string, ttl: integer, repo?: boolean, account?: boolean, key?: fun(variant: any): string, fetch: fun(callback: fun(data: any), root?: string, variant?: any) }
---@return CacheResource
function M.resource(spec)
  local R = {}

  local function locate(variant, root)
    if spec.repo then
      root = root or current_root()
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
          callback(entry.data)
        end)
        return
      end
    end

    _cache[id] = { resource = spec, root = root, variant = variant, waiters = { callback } }
    fetch(id)
  end

  function R.is_cached(variant)
    local entry = _cache[(locate(variant))]
    return entry ~= nil and entry.data ~= nil and (M.now() - entry.ts) < spec.ttl
  end

  function R.drop()
    local root = spec.repo and current_root() or nil

    drop_where(function(entry)
      return entry.resource == spec and entry.root == root
    end)
  end

  return R
end

function M.drop_account()
  drop_where(function(entry)
    return entry.resource.account == true
  end)
end

return M
