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

local function jump_action(match, state)
  second_stage(match, state)
end

local function create_text_object_action(op, text_obj)
  return function(match, state)
    second_stage(match, state, {
      action = function(match2)
        local original_win = vim.api.nvim_get_current_win()
        local original_pos = vim.api.nvim_win_get_cursor(original_win)

        vim.api.nvim_win_call(match2.win, function()
          vim.api.nvim_win_set_cursor(match2.win, match2.pos)
          local line = vim.fn.getline(".")
          local col = vim.fn.col(".")
          local char = line:sub(col, col)

          local motion_map = {
            ["("] = op .. text_obj .. ")",
            ["["] = op .. text_obj .. "]",
            ["{"] = op .. text_obj .. "}",
            ["<"] = op .. text_obj .. ">",
            ['"'] = op .. text_obj .. '"',
            ["'"] = op .. text_obj .. "'",
            ["`"] = op .. text_obj .. "`",
          }

          local motion = motion_map[char] or (op .. text_obj .. "w")
          vim.cmd("normal! " .. motion)

          if op == "c" then
            vim.cmd("startinsert")
          end
        end)

        if op == "d" or op == "y" then
          vim.api.nvim_set_current_win(original_win)
          vim.api.nvim_win_set_cursor(original_win, original_pos)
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
      action = jump_action,
      labeler = labeler,
    })
  end
end

M.start_of_word = word_boundary([[\<\w]])
M.end_of_word = word_boundary([[\w\>]])

function M.f_motion()
  flash().jump({
    search = { max_length = 1 },
    label = {
      after = true,
      before = false,
      current = true,
    },
  })
end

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
