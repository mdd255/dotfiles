-- A problem in its own tab: the solution file on the left, the statement on the right.
local chrome = require("config.utils.chrome")
local api = require("config.features.hackerrank.api")
local hackerrank = require("config.features.hackerrank")
local solution = require("config.features.hackerrank.solution")
local statement = require("config.features.hackerrank.statement")

local M = {}

local LOADING_ID = "hackerrank_problem"

local function fetch(slug, loading, cb)
  vim.notify(loading, vim.log.levels.INFO, { title = "HackerRank", id = LOADING_ID, timeout = false })

  api.model("GET", "/challenges/" .. slug, nil, "No such problem", function(model, err)
    require("snacks").notifier.hide(LOADING_ID)

    if not model then
      return hackerrank.report(err)
    end

    cb(model)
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

  vim.cmd[command](vim.fn.fnameescape(solution.ensure(track, model, lang)))

  return true
end

local function show_statement(model, in_current_window)
  local buf = vim.api.nvim_create_buf(false, true)
  local lines = statement.render(model)

  table.insert(lines, 2, "https://www.hackerrank.com/challenges/" .. model.slug)
  table.insert(lines, 2, "")
  -- names must be unique, so the number goes in the path and the tail stays readable
  vim.api.nvim_buf_set_name(buf, ("hackerrank://%d/HackerRank"):format(buf))
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].filetype = "markdown"
  vim.bo[buf].modifiable = false
  vim.bo[buf].bufhidden = "wipe"
  vim.b[buf].hackerrank_statement = true

  local win = 0

  if in_current_window then
    vim.api.nvim_win_set_buf(win, buf)
  else
    win = vim.api.nvim_open_win(buf, false, { split = "right" })
  end

  -- local to this buffer, so another file shown in the window keeps its gutter
  local options = vim.wo[win][0]
  options.wrap = true
  options.linebreak = true
  -- the cursor line keeps its markup hidden too
  options.concealcursor = "nvic"
  options.foldcolumn = "0"
  chrome.bare(win)
end

local function is_problem(buf)
  return vim.b[buf].hackerrank_statement == true or solution.of(buf) ~= nil
end

--- Whether this tab shows a problem.
function M.shown_here()
  return vim.iter(vim.api.nvim_tabpage_list_wins(0)):any(function(win)
    return is_problem(vim.api.nvim_win_get_buf(win))
  end)
end

--- Closes the problem of this tab: the solution, the statement and their input and result panes.
---@return boolean closed  false when the current window is neither a solution nor a statement
function M.close()
  local current = vim.api.nvim_get_current_win()

  if not is_problem(vim.api.nvim_win_get_buf(current)) then
    return false
  end

  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    local buf = vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_buf(win)

    if buf and win ~= current and (is_problem(buf) or vim.b[buf].hackerrank_pane) then
      vim.api.nvim_win_close(win, false)
    end
  end

  -- last, and as :q does it, since it may be the only window left
  vim.cmd.quit()

  return true
end

function M.open(item)
  fetch(item.slug, "Loading problem...", function(model)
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

--- Opens this solution's problem page in the browser.
function M.browse()
  local context = solution.of(0)

  if not context then
    return hackerrank.notify("Not a HackerRank solution", vim.log.levels.WARN)
  end

  local _, err = vim.ui.open(require("config.features.hackerrank.api").problem_url(context.slug))

  if err then
    hackerrank.notify(err, vim.log.levels.ERROR)
  end
end

--- Picks another language for the solution in this window.
function M.switch_language()
  local context = solution.of(0)

  if not context then
    return hackerrank.notify("Not a HackerRank solution", vim.log.levels.WARN)
  end

  -- the answer and the choice come later, by when another window may have focus
  local win = vim.api.nvim_get_current_win()

  fetch(context.slug, "Loading languages...", function(model)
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
