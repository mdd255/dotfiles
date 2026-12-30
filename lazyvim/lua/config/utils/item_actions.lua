-- Actions on the picked items of a list. An action is data:
--   text, hl       its menu entry
--   takes?         "each" (default) picked item, only "one", or "all" of them together; what follows calls
--                  one of those a subject
--   argv(subject, answer?)  the command
--   terminal?      run it in a terminal; a table gives the terminal's opts
--   kind?          what it makes stale: the domain's kind when not stated, nothing for a terminal command
--   ask?                    what to ask for first; no answer, or an empty one, skips that subject.
--                           A table: `prompt`, `default?` (each a string or a function of the subject),
--                           `multiline?`, `skip_unchanged?` (the default given back skips too). A
--                           picker of its own is a function (subject, reply).
--   allow_empty?   an empty answer is one, such as clearing a body
--   confirm?(items)         prompt for a dangerous one
--   info?, success, failed  what to say, as functions of (subject, answer)
--   reads_github?  its command leaves GitHub as it was, as `gh pr checkout` does
-- One that is no single command has a `run(subject, reopen)` instead.
--
-- The domain says how things are done:
--   change(kind, subjects, words)  run the commands, then drop what is stale
--   kind?, reopen?, notify?
--   cwd?                           where a terminal command runs, when not the current directory
--   stale?(kind)                   drop what a terminal command of that kind has made stale
--   terminal?(argv, opts?, kind?)  open terminals its own way instead
local pickers = require("config.utils.picker")
local input = require("config.utils.input")

local M = {}

local function subjects_of(action, items)
  if action.takes == "all" then
    return { items }
  end

  return items
end

--- Show the prompt `ask` describes. `reply` gets nil on cancel.
local function prompt_for(ask, subject, reply)
  local function of(value)
    if type(value) == "function" then
      return value(subject)
    end

    return value
  end

  local prompt, default = of(ask.prompt), of(ask.default)

  local function answer(text)
    if ask.skip_unchanged and text == default then
      text = nil
    end

    reply(text)
  end

  local function cancel()
    reply(nil)
  end

  if ask.multiline then
    input.editor_input(prompt, vim.split(default or "", "\n", { plain = true }), answer, cancel)
  else
    input.custom_input(prompt, { default = default, on_cancel = cancel }, answer)
  end
end

local function answered(action)
  local ask = action.ask

  return ask
    and function(subject, reply)
      local function heard(answer)
        if answer == "" and not action.allow_empty then
          answer = nil
        end

        reply(answer)
      end

      if type(ask) == "function" then
        ask(subject, heard)
      else
        prompt_for(ask, subject, heard)
      end
    end
end

--- Without a kind nothing goes stale. A terminal command does not reopen.
local function open_terminal(domain, argv, opts, kind)
  local with = vim.tbl_extend("force", opts or {}, { cwd = domain.cwd })

  if kind then
    local stale = assert(domain.stale, "no `stale` for a terminal command of kind " .. kind)

    with.on_exit = function()
      stale(kind)
    end
  end

  require("config.utils.editor").term_cmd(argv, with)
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
      local argv = action.argv(subject)

      if domain.terminal then
        domain.terminal(argv, opts, action.kind)
      else
        open_terminal(domain, argv, opts, action.kind)
      end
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
