local exec = require("config.utils.exec")
local input = require("config.utils.input")

local M = {}

-- Returns per-command on_success/on_failure hooks that run `on_done` once after
-- `n` commands have finished (success or failure), if at least one succeeded, or `partial` says a
-- failed one may still have changed something. Then `done` hears whether any succeeded.
local function once_after(n, on_done, partial, done)
  local pending, any_ok = n, false

  local function finish(ok)
    any_ok = any_ok or ok
    pending = pending - 1

    if pending > 0 then
      return
    end

    if any_ok or partial then
      on_done()
    end

    if done then
      done(any_ok)
    end
  end

  return function()
    finish(true)
  end, function()
    finish(false)
  end
end

--- A command that changes what a picker shows, run once per picked item.
---@class Mutation
---@field notify table vim.notify opts
---@field changed fun() drops what is now stale and reopens what should be shown
---@field command fun(item: any, answer?: any): string[]
---@field success fun(item: any, answer?: any): string
---@field failed fun(item: any, answer?: any): string
---@field info? fun(item: any, answer?: any): string
---@field confirm? fun(items: any[]): string prompt; set for dangerous mutations
---@field ask? fun(item: any, reply: fun(answer?: any)) input needed per item; reply(nil) skips it
---@field quiet? boolean report failures only
---@field stale_on_failure? boolean a failed command may have got partway, so call `changed` anyway
---@field done? fun(ok: boolean) called once after the batch, after `changed`
---@field cwd? string

--- Confirm if dangerous, run on every item, then call `changed` once for the batch.
---@param mutation Mutation
---@param items any[]
function M.apply(mutation, items)
  local function run()
    local on_success, on_failure = once_after(#items, mutation.changed, mutation.stale_on_failure, mutation.done)

    local function send(item, answer)
      exec.exec_async(mutation.command(item, answer), {
        notify = mutation.notify,
        info_label = mutation.info and mutation.info(item, answer),
        success_label = mutation.success(item, answer),
        failed_label = mutation.failed(item, answer),
        on_success = on_success,
        on_failure = on_failure,
        suppress_notify = mutation.quiet,
        cwd = mutation.cwd,
      })
    end

    if not mutation.ask then
      for _, item in ipairs(items) do
        send(item)
      end

      return
    end

    -- one prompt at a time, so that they do not stack on top of each other
    local function ask(i)
      local item = items[i]

      if item == nil then
        return
      end

      mutation.ask(item, function(answer)
        if answer == nil then
          on_failure()
        else
          send(item, answer)
        end

        ask(i + 1)
      end)
    end

    ask(1)
  end

  if mutation.confirm then
    input.confirm_dangerous(mutation.confirm(items), run)
  else
    run()
  end
end

--- Single-command mutations that share one refresh.
---@param notify table vim.notify opts
---@param changed fun()
---@return fun(cmd: string[], words: table) run words: success_label, failed_label, info_label?, confirm?, quiet?, cwd?, stale_on_failure?, done?
function M.mutator(notify, changed)
  return function(cmd, words)
    M.apply({
      notify = notify,
      changed = changed,
      quiet = words.quiet,
      cwd = words.cwd,
      stale_on_failure = words.stale_on_failure,
      done = words.done,
      confirm = words.confirm and function()
        return words.confirm
      end,
      command = function()
        return cmd
      end,
      info = function()
        return words.info_label
      end,
      success = function()
        return words.success_label
      end,
      failed = function()
        return words.failed_label
      end,
    }, { cmd })
  end
end

return M
