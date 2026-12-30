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

  --- What to call once a change of this kind has happened.
  ---@param reopen? fun() opens the picker to show next
  ---@param root? string
  ---@return fun()
  function C.changed(kind, reopen, root)
    stale_of(kind)

    return function()
      C.stale(kind, root)

      if reopen then
        reopen()
      end
    end
  end

  ---@param cmd string[]
  ---@param words table as for mutation.mutator, plus `reopen`; `after` runs on success, once nothing
  --- stale is left, and `on_failure` on failure
  ---@param root? string the repo whose data is stale
  function C.run(kind, cmd, words, root)
    local changed = C.changed(kind, words.reopen, root)

    local function done(ok)
      local follow = words.on_failure

      if ok then
        follow = words.after
      end

      if follow then
        follow()
      end
    end

    mutation.mutator(notify, changed)(cmd, vim.tbl_extend("force", words, { done = done }))
  end

  --- Run in a terminal. The lists are stale once the job exits, however it went.
  ---@param cmd string[]
  function C.terminal(kind, cmd)
    require("config.utils.editor").term_cmd(cmd, { on_exit = C.changed(kind) })
  end

  return C
end

return M
