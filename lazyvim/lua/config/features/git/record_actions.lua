-- The actions of a listed record (a PR, a run), bound to the flow repo it was listed from. One that changes something is described as data:
--   argv(record, answer)  the command
--   ask?(record, reply)   what to ask for first; no answer, or an empty one, cancels
--   allow_empty?          an empty answer is one, such as clearing a body
--   confirm?              prompt for a dangerous one, `%s` is the record's label
--   info?, success        notifications, followed by the record's label
--   failed                notification, followed by the error
--   kind?                 what it makes stale, when not the list's kind (see change.lua)
--   reads_github?         its command leaves GitHub as it was, as `gh pr checkout` does
-- Others have a `run(record)` of their own.
local pickers = require("config.utils.picker")
local repository = require("config.features.git.repo")

local M = {}

--- The flow repo a listed record came from.
function M.repo(record)
  return repository.at(record.root)
end

--- Give every described action its `run`.
local function describe(kind, actions)
  for _, action in ipairs(actions) do
    if action.argv then
      action.run = function(record)
        local function send(answer)
          record.repo.change(action.kind or kind, action.argv(record, answer), {
            confirm = action.confirm and action.confirm:format(record.label),
            info_label = action.info and (action.info .. record.label .. "..."),
            success_label = action.success .. record.label,
            failed_label = action.failed,
            reads_github = action.reads_github,
          })
        end

        if not action.ask then
          send()
          return
        end

        action.ask(record, function(answer)
          if answer and (answer ~= "" or action.allow_empty) then
            send(answer)
          end
        end)
      end
    end
  end
end

---@param kind "remote"|"runs" what a change of these records makes stale
---@param spec table `actions`, plus `id(record)` and `title(record)`, which label a record `#id title`
---@return fun(record: table): table, fun(opts: table, preview?: table) bind returns what the actions get,
--- which is the record with its `repo`, `id` and `label`, and what opens their menu
function M.menu(kind, spec)
  describe(kind, spec.actions)

  return function(record)
    local id = tostring(spec.id(record))
    local ctx = vim.tbl_extend("force", record, {
      repo = M.repo(record),
      id = id,
      label = "#" .. id .. " " .. spec.title(record),
    })

    local function show(opts, preview)
      local items = vim.tbl_map(function(action)
        return { text = action.text, hl = action.hl, run = action.run, preview = preview }
      end, spec.actions)

      pickers.action_menu(items, ctx, nil, opts)
    end

    return ctx, show
  end
end

return M
