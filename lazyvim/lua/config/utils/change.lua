-- Commands that make cached data stale: each domain says which lists each kind of change drops.
local exec = require("config.utils.exec")
local input = require("config.utils.input")

local M = {}

--- Open a terminal. `changed` runs once the job exits, however it went.
---@param argv string[]
---@param opts? table as for editor.term_cmd
---@param changed? fun()
function M.terminal(argv, opts, changed)
  require("config.utils.editor").term_cmd(argv, vim.tbl_extend("force", opts or {}, { on_exit = changed }))
end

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
---@field cwd? string|fun(cmd: string[]): string
---@field gate? fun(cmd: string[], go: fun(), refused: fun()) a say over whether commands run

--- Confirm if dangerous, run on every item, then call `changed` once for the batch.
---@param mutation Mutation
---@param items any[]
local function apply(mutation, items)
  local on_success, on_failure = once_after(#items, mutation.changed, mutation.stale_on_failure, mutation.done)
  local gate = mutation.gate or function(_, go)
    go()
  end

  local function send(item, answer)
    local cmd = mutation.command(item, answer)
    local cwd = mutation.cwd

    if type(cwd) == "function" then
      cwd = cwd(cmd)
    end

    exec.exec_async(cmd, {
      notify = mutation.notify,
      info_label = mutation.info and mutation.info(item, answer),
      success_label = mutation.success(item, answer),
      failed_label = mutation.failed(item, answer),
      on_success = on_success,
      on_failure = on_failure,
      suppress_notify = mutation.quiet,
      cwd = cwd,
    })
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
        -- the command is only known once answered, so the gate is per item here
        gate(mutation.command(item, answer), function()
          send(item, answer)
        end, on_failure)
      end

      ask(i + 1)
    end)
  end

  local function start()
    if mutation.ask then
      ask(1)
      return
    end

    for _, item in ipairs(items) do
      send(item)
    end
  end

  local function confirmed()
    if mutation.confirm then
      input.confirm_dangerous(mutation.confirm(items), start)
    else
      start()
    end
  end

  if mutation.ask or not mutation.gate then
    confirmed()
    return
  end

  -- one gate for the batch: nothing ran when it refuses, so nothing is stale
  gate(mutation.command(items[1]), confirmed, function()
    if mutation.done then
      mutation.done(false)
    end
  end)
end

---@param notify table vim.notify opts
---@param kinds table<string, { drop: fun(root?: string) }[]> what each kind of change makes stale
function M.new(notify, kinds)
  local C = {}

  local function stale_of(kind)
    return assert(kinds[kind], "unknown kind of change: " .. tostring(kind))
  end

  --- Forget what a change of this kind, already made, has made stale.
  ---@param root? string
  function C.stale(kind, root)
    for _, resource in ipairs(stale_of(kind)) do
      resource.drop(root)
    end
  end

  local function changed_of(kind, reopen, root)
    stale_of(kind)

    return function()
      C.stale(kind, root)

      if reopen then
        reopen()
      end
    end
  end

  --- Run one command per item: what is stale is dropped, and the follow-ups run, once for the batch.
  ---@param items any[]
  ---@param spec table a Mutation without `notify`, `changed` and `done`, plus `reopen`, which follows the
  --- drop; `after` runs when any command succeeded, once nothing stale is left, and `on_failure` when none did
  ---@param root? string the repo whose data is stale
  function C.each(kind, items, spec, root)
    assert(spec.done == nil, "`done` is not a follow-up: use `after` or `on_failure`")

    local function done(ok)
      local follow = spec.on_failure

      if ok then
        follow = spec.after
      end

      if follow then
        follow()
      end
    end

    local batch = vim.tbl_extend("force", spec, {
      notify = notify,
      changed = changed_of(kind, spec.reopen, root),
      done = done,
    })

    apply(batch, items)
  end

  --- The same for one command, described by its words instead of functions of an item.
  ---@param cmd string[]
  ---@param words table success_label, failed_label, info_label?, confirm?, quiet?, cwd?, stale_on_failure?,
  --- reopen?, after?, on_failure?
  ---@param root? string
  function C.run(kind, cmd, words, root)
    local function word(name)
      return function()
        return words[name]
      end
    end

    C.each(
      kind,
      { cmd },
      vim.tbl_extend("force", words, {
        command = function()
          return cmd
        end,
        info = word("info_label"),
        success = word("success_label"),
        failed = word("failed_label"),
        confirm = words.confirm and word("confirm"),
      }),
      root
    )
  end

  --- The same, for a command of some kind: the lists are stale once it exits.
  ---@param argv string[]
  ---@param opts? table as for editor.term_cmd
  function C.terminal(kind, argv, opts)
    M.terminal(argv, opts, changed_of(kind))
  end

  return C
end

return M
