-- Actions on the picked items of a list. An action is data:
--   text, hl       its menu entry
--   takes?         "each" (default) picked item, only "one", or "all" of them together; what follows calls
--                  one of those a subject
--   argv(subject, answer?)  the command
--   terminal?      run it in a terminal; a table gives the terminal's opts
--   kind?          what it makes stale: the domain's kind when not stated, nothing for a terminal command
--   ask?(subject, reply)    what to ask for first; no answer, or an empty one, skips that subject
--   allow_empty?   an empty answer is one, such as clearing a body
--   confirm?(items)         prompt for a dangerous one
--   info?, success, failed  what to say, as functions of (subject, answer)
--   reads_github?  its command leaves GitHub as it was, as `gh pr checkout` does
-- One that is no single command has a `run(subject, reopen)` instead.
--
-- The domain says how things are done:
--   change(kind, subjects, words)  run the commands, then drop what is stale
--   terminal(argv, opts?, kind?)   the same in a terminal; without a kind nothing goes stale
--   kind?, reopen?, notify?
local pickers = require("config.utils.picker")

local M = {}

local function subjects_of(action, items)
  if action.takes == "all" then
    return { items }
  end

  return items
end

local function answered(action)
  return action.ask
    and function(subject, reply)
      action.ask(subject, function(answer)
        if answer == "" and not action.allow_empty then
          answer = nil
        end

        reply(answer)
      end)
    end
end

---@param items any[] what is picked
function M.perform(action, items, domain)
  if #items == 0 then
    return
  end

  if action.takes == "one" and #items > 1 then
    local name = action.text:gsub("^[^%a]+", "")
    local message = string.format("%s takes one item, %d are picked", name, #items)
    vim.notify(message, vim.log.levels.WARN, domain.notify)
    return
  end

  local subjects = subjects_of(action, items)

  if action.run then
    for _, subject in ipairs(subjects) do
      action.run(subject, domain.reopen)
    end

    return
  end

  if action.terminal then
    local opts = type(action.terminal) == "table" and action.terminal or nil

    for _, subject in ipairs(subjects) do
      domain.terminal(action.argv(subject), opts, action.kind)
    end

    return
  end

  domain.change(action.kind or domain.kind, subjects, {
    command = action.argv,
    info = action.info,
    success = action.success,
    failed = action.failed,
    confirm = action.confirm and function()
      return action.confirm(items)
    end,
    ask = answered(action),
    reads_github = action.reads_github,
    reopen = domain.reopen,
  })
end

--- Menu of what can be done with `items`.
---@param opts? table menu_picker opts
---@param preview? table shown beside every entry
function M.menu(actions, items, domain, opts, preview)
  local entries = vim.tbl_map(function(action)
    return {
      text = action.text,
      hl = action.hl,
      preview = preview,
      run = function()
        M.perform(action, items, domain)
      end,
    }
  end, actions)

  pickers.action_menu(entries, items, opts)
end

return M
