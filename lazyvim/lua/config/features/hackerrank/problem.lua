-- A problem in its own tab: the statement on the left, the solution file on the right.
local api = require("config.features.hackerrank.api")
local hackerrank = require("config.features.hackerrank")
local solution = require("config.features.hackerrank.solution")
local statement = require("config.features.hackerrank.statement")

local M = {}

--- Which problem a buffer solves, or nil.
function M.context(buf)
  return solution.identify(hackerrank.config.root, vim.api.nvim_buf_get_name(buf))
end

local function fetch(slug, cb)
  api.request("GET", "/challenges/" .. slug, nil, function(data, err)
    if not data or not data.model then
      return hackerrank.report(err or "No such problem")
    end

    cb(data.model)
  end)
end

--- What the problem offers that there is a file type for, by name.
local function offered(languages)
  local out = vim.tbl_filter(function(lang)
    return solution.LANGS[lang] ~= nil
  end, languages or {})

  table.sort(out, function(a, b)
    return solution.LANGS[a].name:lower() < solution.LANGS[b].name:lower()
  end)

  return out
end

--- The default language when the problem offers it, else the first usable one, else nil.
function M.pick_lang(track, languages, default)
  local choices = track == "sql" and { "mysql" } or { default, "typescript", "go" }
  local available = offered(languages)

  for _, lang in ipairs(choices) do
    if vim.tbl_contains(available, lang) then
      return lang
    end
  end

  return available[1]
end

local function edit_solution(model, track, lang, command)
  if not vim.tbl_contains(model.languages or {}, lang) then
    return hackerrank.notify(("%s is not offered for this problem"):format(lang), vim.log.levels.WARN)
  end

  local path = solution.path(hackerrank.config.root, track, model.slug, lang)

  solution.open_or_create(path, solution.compose(model, lang))
  vim.cmd[command](vim.fn.fnameescape(path))

  return true
end

local function show_statement(model, in_current_window)
  local buf = vim.api.nvim_create_buf(false, true)
  local lines = statement.render(model)

  table.insert(lines, 2, "https://www.hackerrank.com/challenges/" .. model.slug)
  table.insert(lines, 2, "")
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].filetype = "markdown"
  vim.bo[buf].modifiable = false
  vim.bo[buf].bufhidden = "wipe"

  local win = 0

  if in_current_window then
    vim.api.nvim_win_set_buf(win, buf)
  else
    win = vim.api.nvim_open_win(buf, false, { split = "left" })
  end

  -- local to this buffer, so another file shown in the window keeps its gutter
  local options = vim.wo[win][0]
  options.wrap = true
  options.linebreak = true
  options.number = false
  options.relativenumber = false
  options.signcolumn = "no"
  options.foldcolumn = "0"
  options.statuscolumn = ""
end

function M.open(item)
  fetch(item.slug, function(model)
    local lang = M.pick_lang(item.track, model.languages, hackerrank.config.lang)

    if not lang then
      vim.cmd.tabnew()
      vim.bo.bufhidden = "wipe"
      show_statement(model, true)
      return hackerrank.notify("This problem offers no language that can be edited here", vim.log.levels.WARN)
    end

    if edit_solution(model, item.track, lang, "tabedit") then
      show_statement(model)
    end
  end)
end

--- Picks another language for the solution in this window.
function M.switch_language()
  local context = M.context(0)

  if not context then
    return hackerrank.notify("Not a HackerRank solution", vim.log.levels.WARN)
  end

  -- the answer and the choice come later, by when another window may have focus
  local win = vim.api.nvim_get_current_win()

  fetch(context.slug, function(model)
    local items = vim.tbl_map(function(lang)
      local current = lang == context.lang and "  (current)" or ""
      return { text = solution.LANGS[lang].name .. current, value = lang }
    end, offered(model.languages))

    require("config.utils.picker").menu_picker(items, function(item)
      if item.value == context.lang or not vim.api.nvim_win_is_valid(win) then
        return
      end

      vim.api.nvim_set_current_win(win)

      if edit_solution(model, context.track, item.value, "edit") then
        hackerrank.notify("Switched to " .. solution.LANGS[item.value].name)
      end
    end, { title = "Language", height = 0.6 })
  end)
end

return M
