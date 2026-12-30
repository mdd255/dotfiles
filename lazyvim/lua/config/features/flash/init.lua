-- Flash.nvim motions and text-object actions used by plugins/flash.lua.
local M = {}

local TEXT_OBJECT_PATTERN = [=[\([([{<]\|\w\@<!["'`]\)]=]

local function flash()
  return require("flash")
end

local function format_first_match(opts)
  -- first label red, second label default (blue)
  return {
    { opts.match.label1, "FlashLabelFirst" },
    { opts.match.label2, opts.hl_group },
  }
end

local function format_second_match(opts)
  return {
    { opts.match.label2, opts.hl_group },
  }
end

-- two-key labels: label1 picks a group, label2 picks within it
local function labeler(matches, state)
  local labels = state:labels()

  for m, match in ipairs(matches) do
    match.label1 = labels[math.floor((m - 1) / #labels) + 1]
    match.label2 = labels[(m - 1) % #labels + 1]
    match.label = match.label1
  end
end

-- second-stage jump limited to matches sharing the chosen first label
local function second_stage(match, state, extra)
  state:hide()

  flash().jump(vim.tbl_extend("force", {
    search = { max_length = 0 },
    highlight = { matches = false },
    label = {
      after = { 0, 2 },
      format = format_second_match,
    },
    matcher = function(win)
      return vim.tbl_filter(function(m)
        return m.label == match.label and m.win == win
      end, state.results)
    end,
    labeler = function(matches)
      for _, m in ipairs(matches) do
        m.label = m.label2
      end
    end,
  }, extra or {}))
end

-- the operator and object for the bracket or quote under the cursor, else the word
local function text_object_keys(op, text_obj)
  local col = vim.fn.col(".")
  local char = vim.fn.getline("."):sub(col, col)
  local closers = { ["("] = ")", ["["] = "]", ["{"] = "}", ["<"] = ">", ['"'] = '"', ["'"] = "'", ["`"] = "`" }

  return op .. text_obj .. (closers[char] or "w")
end

-- a change moves to the target and types the keys: `:normal!` would leave insert mode on return
local function change(target, text_obj)
  vim.api.nvim_set_current_win(target.win)
  vim.api.nvim_win_set_cursor(target.win, target.pos)
  vim.api.nvim_feedkeys(text_object_keys("c", text_obj), "ni", false)
end

-- delete and yank leave the cursor on the text it was on, which an extmark follows
local function act_and_return(op, target, text_obj)
  local win = vim.api.nvim_get_current_win()
  local buf = vim.api.nvim_get_current_buf()
  local ns = vim.api.nvim_create_namespace("flash_text_object")
  local row, col = unpack(vim.api.nvim_win_get_cursor(win))
  local mark = vim.api.nvim_buf_set_extmark(buf, ns, row - 1, col, {})

  vim.api.nvim_win_call(target.win, function()
    vim.api.nvim_win_set_cursor(target.win, target.pos)
    vim.cmd("normal! " .. text_object_keys(op, text_obj))
  end)

  local pos = vim.api.nvim_buf_get_extmark_by_id(buf, ns, mark, {})
  vim.api.nvim_buf_del_extmark(buf, ns, mark)
  vim.api.nvim_set_current_win(win)
  vim.api.nvim_win_set_cursor(win, { pos[1] + 1, pos[2] })
end

local function create_text_object_action(op, text_obj)
  return function(match, state)
    second_stage(match, state, {
      action = function(target)
        if op == "c" then
          change(target, text_obj)
        else
          act_and_return(op, target, text_obj)
        end
      end,
    })
  end
end

local function word_boundary(pattern)
  return function()
    flash().jump({
      search = { mode = "search" },
      label = {
        after = true,
        before = false,
        current = false,
        uppercase = false,
        format = format_first_match,
      },
      pattern = pattern,
      action = second_stage,
      labeler = labeler,
    })
  end
end

M.start_of_word = word_boundary([[\<\w]])
M.end_of_word = word_boundary([[\w\>]])

--- Jump to a bracket/quote, then apply `op` + `text_obj` ("i"/"a") at the chosen target.
function M.text_object(op, text_obj)
  return function()
    flash().jump({
      pattern = TEXT_OBJECT_PATTERN,
      search = { mode = "search" },
      label = {
        after = true,
        before = false,
        current = true,
        format = format_first_match,
      },
      action = create_text_object_action(op, text_obj),
      labeler = labeler,
    })
  end
end

return M
