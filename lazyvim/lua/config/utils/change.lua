-- Commands that make cached data stale: each domain says which lists each kind of change drops.
local mutation = require("config.utils.mutation")

local M = {}

---@param notify table vim.notify opts
---@param kinds table<string, { drop: fun(root?: string) }[]> what each kind of change makes stale
function M.new(notify, kinds)
  local C = {}

  local function stale_of(kind)
    return assert(kinds[kind], "unknown kind of change: " .. tostring(kind))
  end

  --- Refuse an unknown kind, for a caller that has work to do before the change runs.
  function C.check(kind)
    stale_of(kind)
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

    mutation.apply(batch, items)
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

  --- Run in a terminal. The lists are stale once the job exits, however it went.
  ---@param cmd string[]
  function C.terminal(kind, cmd)
    require("config.utils.editor").term_cmd(cmd, { on_exit = changed_of(kind) })
  end

  return C
end

return M
