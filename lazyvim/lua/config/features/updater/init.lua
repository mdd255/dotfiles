-- Plugin (lazy) + mason updates: on demand (dashboard) and automatically every day.
local M = {}

local uv = vim.uv or vim.loop
local INTERVAL_S = 24 * 60 * 60
local CHECK_EVERY_MS = 60 * 60 * 1000 -- long-running sessions re-check hourly
local LOCK_STALE_S = 60 * 60

local state_dir = vim.fn.stdpath("state")
local stamp_file = state_dir .. "/auto-update.stamp"
local lock_file = state_dir .. "/auto-update.lock"

local function notify(msg, level)
  -- not vim.notify: noice's merged notify view drops the per-message timeout
  Snacks.notifier.notify(msg, level or vim.log.levels.INFO, { title = " Auto update", timeout = 10000 })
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
--- on_done runs after all installs finish.
---@param on_done fun(updated: string[], failed: string[])
local function update_mason(on_done)
  local ok, registry = pcall(require, "mason-registry")

  if not ok then
    on_done({}, {})
    return
  end

  registry.refresh(function()
    vim.schedule(function()
      local updated, failed = {}, {}
      local pending = 1

      local function step()
        pending = pending - 1

        if pending == 0 then
          on_done(updated, failed)
        end
      end

      local function install(pkg)
        local from, to = pkg:get_installed_version(), pkg:get_latest_version()

        if from == to or pkg:is_installing() then
          return
        end

        pkg:install({}, function(success)
          vim.schedule(function()
            if success then
              table.insert(updated, pkg.name)
            else
              table.insert(failed, pkg.name)
            end

            step()
          end)
        end)

        -- counted once started: the callback cannot run before this returns
        pending = pending + 1
      end

      -- nothing here may throw past `step`, which gives the lock back
      local listed, err = pcall(function()
        for _, pkg in ipairs(registry.get_installed_packages()) do
          if not pcall(install, pkg) then
            table.insert(failed, pkg.name)
          end
        end
      end)

      if not listed then
        table.insert(failed, tostring(err))
      end

      step()
    end)
  end)
end

--- One summary block: count and one line per item, plus failures.
local function section(label, updated, failed)
  local lines = { string.format("- %s updated(%d):", label, #updated) }

  for _, item in ipairs(updated) do
    table.insert(lines, "  + " .. item)
  end

  if #failed > 0 then
    table.insert(lines, "  failed: " .. table.concat(failed, ", "))
  end

  return table.concat(lines, "\n")
end

local function update(show, on_done)
  local pending = 2
  local summary = {}
  local has_failure = false

  local function finish()
    pending = pending - 1

    if pending > 0 then
      return
    end

    -- first: a summary that cannot be shown must not keep the lock
    on_done()

    -- plugins first, whichever finishes first
    notify(summary.plugins .. "\n" .. summary.mason, has_failure and vim.log.levels.WARN or nil)
  end

  local runner = require("lazy").update({ show = show })

  local function plugin_results()
    local updated, failed = {}, {}

    for _, plugin in pairs(require("lazy.core.config").plugins) do
      local u = plugin._.updated

      if require("lazy.core.plugin").has_errors(plugin) then
        table.insert(failed, plugin.name)
      elseif u and u.from ~= u.to then
        table.insert(updated, plugin.name)
      end
    end

    table.sort(updated)
    has_failure = has_failure or #failed > 0

    return section("Plugins", updated, failed)
  end

  runner:wait(function()
    local ok, result = pcall(plugin_results)
    has_failure = has_failure or not ok
    summary.plugins = ok and result or ("- Plugins: " .. tostring(result))
    finish()
  end)

  update_mason(function(updated, failed)
    has_failure = has_failure or #failed > 0
    summary.mason = section("LSP", updated, failed)
    finish()
  end)
end

--- Update plugins and mason packages, unless an update is already running. Counts as today's update.
---@param opts? { show?: boolean }  show: open the Lazy window (default true)
function M.update_all(opts)
  vim.fn.mkdir(state_dir, "p")

  if not acquire_lock() then
    notify("An update is already running", vim.log.levels.WARN)
    return
  end

  -- stamp first: a failed or interrupted run waits for the next interval instead of retrying every hour
  write_stamp()
  local ok, err = pcall(update, not opts or opts.show ~= false, release_lock)

  if not ok then
    release_lock()
    notify("Update failed: " .. tostring(err), vim.log.levels.ERROR)
  end
end

local function run_if_due()
  if os.time() - read_stamp() >= INTERVAL_S then
    M.update_all({ show = false })
  end
end

--- Run update_all in the background at most once every day.
function M.schedule_daily()
  vim.fn.mkdir(state_dir, "p")
  -- let startup settle (sessions, LSP) before hitting git and the network
  vim.defer_fn(run_if_due, 30 * 1000)
  uv.new_timer():start(CHECK_EVERY_MS, CHECK_EVERY_MS, vim.schedule_wrap(run_if_due))
end

return M
