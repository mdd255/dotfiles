-- The actions of a listed record (a PR, a run), bound to the flow repo it was listed from. One that
-- changes something is described as data, as in config/utils/item_actions.lua, with:
--   argv(record, answer)  the command
--   confirm?              prompt for a dangerous one, `%s` is the record's label
--   info?, success        notifications, followed by the record's label
--   failed                notification, followed by the error
-- Others have a `run(record)` of their own.
local item_actions = require("config.utils.item_actions")
local repository = require("config.features.git.repo")
local changes = require("config.features.git.change")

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
    -- through the flow repo, so under the repo account
    terminal = function(argv, opts, stale)
      if stale then
        opts = vim.tbl_extend("force", opts or {}, {
          on_exit = function()
            changes.stale(stale, record.root)
          end,
        })
      end

      record.repo.terminal(argv, opts)
    end,
    change = function(stale, records, words)
      for _, record in ipairs(records) do
        local function send(answer)
          record.repo.change(stale, words.command(record, answer), {
            confirm = words.confirm and words.confirm(),
            info_label = words.info and words.info(record),
            success_label = words.success(record),
            failed_label = words.failed(record),
            reads_github = words.reads_github,
          })
        end

        if not words.ask then
          send()
        else
          words.ask(record, function(answer)
            if answer ~= nil then
              send(answer)
            end
          end)
        end
      end
    end,
  }
end

---@param kind "remote"|"runs" what a change of these records makes stale
---@param spec table `actions`, plus `id(record)` and `title(record)`, which label a record `#id title`
---@return fun(record: table): table, fun(opts: table, preview?: table) bind returns what the actions get,
--- which is the record with its `repo`, `id` and `label`, and what opens their menu
function M.menu(kind, spec)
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
