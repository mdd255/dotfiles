-- Plugin (lazy) + mason updates: on demand (dashboard) and automatically once a day.
local M = {}

local uv = vim.uv or vim.loop
local INTERVAL_S = 8 * 60 * 60
local CHECK_EVERY_MS = 60 * 60 * 1000 -- long-running sessions re-check hourly
local LOCK_STALE_S = 60 * 60

local state_dir = vim.fn.stdpath("state")
local stamp_file = state_dir .. "/auto-update.stamp"
local lock_file = state_dir .. "/auto-update.lock"

local function notify(msg, level)
  vim.notify(msg, level or vim.log.levels.INFO, { title = "Update" })
end

local function read_stamp()
  local f = io.open(stamp_file, "r")

  if not f then
    return 0
  end

  local ts = tonumber(f:read("*l")) or 0
  f:close()
  return ts
end

local function write_stamp()
  local f = io.open(stamp_file, "w")

  if f then
    f:write(tostring(os.time()))
    f:close()
  end
end

-- exclusive create, so only one nvim instance runs the update (several open at login)
local function acquire_lock()
  local stat = uv.fs_stat(lock_file)

  if stat and os.time() - stat.mtime.sec > LOCK_STALE_S then
    os.remove(lock_file) -- left behind by a crashed instance
  end

  local fd = uv.fs_open(lock_file, "wx", 420)

  if not fd then
    return false
  end

  uv.fs_close(fd)
  return true
end

local function release_lock()
  os.remove(lock_file)
end

--- Reinstall every mason package whose installed version is not the latest.
---@param on_done? fun(names: string[])
local function update_mason(on_done)
  local ok, registry = pcall(require, "mason-registry")

  if not ok then
    if on_done then
      on_done({})
    end

    return
  end

  registry.refresh(function()
    vim.schedule(function()
      local names = {}

      for _, pkg in ipairs(registry.get_installed_packages()) do
        if pkg:get_installed_version() ~= pkg:get_latest_version() then
          table.insert(names, pkg.name)
          pkg:install()
        end
      end

      if on_done then
        on_done(names)
      end
    end)
  end)
end

--- Update plugins and mason packages.
---@param opts? { show?: boolean, on_done?: fun() }  show: open the Lazy window (default true)
function M.update_all(opts)
  opts = opts or {}
  local show = opts.show ~= false
  local pending = 2
  local summary = {}

  local function finish()
    pending = pending - 1

    if pending > 0 then
      return
    end

    if not show or #summary > 0 then
      notify(#summary > 0 and table.concat(summary, "\n") or "Plugins and mason packages up to date")
    end

    if opts.on_done then
      opts.on_done()
    end
  end

  local runner = require("lazy").update({ show = show })

  runner:wait(function()
    local updated = {}

    for _, plugin in pairs(require("lazy.core.config").plugins) do
      local u = plugin._.updated

      if u and u.from ~= u.to then
        table.insert(updated, plugin.name)
      end
    end

    if #updated > 0 then
      table.insert(summary, "Plugins updated: " .. table.concat(updated, ", "))
    end

    finish()
  end)

  update_mason(function(names)
    if #names > 0 then
      table.insert(summary, "Mason updating: " .. table.concat(names, ", "))
    end

    finish()
  end)
end

local function run_if_due()
  if os.time() - read_stamp() < INTERVAL_S or not acquire_lock() then
    return
  end

  -- stamp first: a failed or interrupted run waits for the next day instead of retrying every hour
  write_stamp()
  local ok, err = pcall(M.update_all, { show = false, on_done = release_lock })

  if not ok then
    release_lock()
    notify("Daily update failed: " .. tostring(err), vim.log.levels.ERROR)
  end
end

--- Run update_all in the background at most once per day.
function M.schedule_daily()
  vim.fn.mkdir(state_dir, "p")
  -- let startup settle (sessions, LSP) before hitting git and the network
  vim.defer_fn(run_if_due, 30 * 1000)
  uv.new_timer():start(CHECK_EVERY_MS, CHECK_EVERY_MS, vim.schedule_wrap(run_if_due))
end

return M
