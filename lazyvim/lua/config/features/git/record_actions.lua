-- The actions of a listed record (a PR, a run), bound to the flow repo it was listed from. One that
-- changes something is described as data, as in config/utils/item_actions.lua, with:
--   argv(record, answer)  the command
--   confirm?              prompt for a dangerous one, `%s` is the record's label
--   info?, success        notifications, followed by the record's label
--   failed                notification, followed by the error
-- Others have a `run(record)` of their own.
local item_actions = require("config.utils.item_actions")
local repository = require("config.features.git.repo")

local M = {}

--- The flow repo a listed record came from.
function M.repo(record)
  return repository.at(record.root)
end

--- The item action of a described one: the record's label completes what it says.
local function item_action(action)
  local function labelled(text, after)
    return text and function(record)
      return text .. record.label .. (after or "")
    end
  end

  return vim.tbl_extend("force", action, {
    takes = "one",
    confirm = action.confirm and function(records)
      return action.confirm:format(records[1].label)
    end,
    info = labelled(action.info, "..."),
    success = labelled(action.success),
    failed = action.failed and function()
      return action.failed
    end,
  })
end

-- no `reopen`: a PR or run list is left closed after a change, unlike a docker or package list
local function domain(kind, record)
  return {
    kind = kind,
    change = function(stale, records, words)
      record.repo.each(stale, records, words)
    end,
  }
end

---@param kind "remote"|"runs" what a change of these records makes stale
---@param spec table `actions`, plus `id(record)` and `title(record)`, which label a record `#id title`
---@return fun(record: table): table, fun(opts: table, preview?: table) bind returns what the actions get,
--- which is the record with its `repo`, `id` and `label`, and what opens their menu
function M.menu(kind, spec)
  -- the runner would open one outside the flow repo: it needs a `run` of its own
  for _, action in ipairs(spec.actions) do
    assert(not action.terminal, "a record action cannot be a terminal command: " .. tostring(action.text))
  end

  local actions = vim.tbl_map(item_action, spec.actions)

  return function(record)
    local id = tostring(spec.id(record))
    local ctx = vim.tbl_extend("force", record, {
      repo = M.repo(record),
      id = id,
      label = "#" .. id .. " " .. spec.title(record),
    })

    local function show(opts, preview)
      item_actions.menu(actions, { ctx }, domain(kind, ctx), opts, preview)
    end

    return ctx, show
  end
end

return M
