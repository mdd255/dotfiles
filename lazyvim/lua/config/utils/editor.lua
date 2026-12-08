local M = {}

local _ts_history = {}

local function _ts_apply(node)
  local sr, sc, er, ec = node:range()

  if vim.fn.mode() ~= "n" then
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<Esc>", true, false, true), "x", false)
  end

  vim.api.nvim_win_set_cursor(0, { sr + 1, sc })
  vim.cmd("normal! v")
  vim.api.nvim_win_set_cursor(0, { er + 1, math.max(0, ec - 1) })
end

function M.ts_expand()
  local mode = vim.fn.mode()

  if mode == "n" then
    _ts_history = {}
    local node = vim.treesitter.get_node()

    if not node then
      return
    end

    table.insert(_ts_history, node)
    _ts_apply(node)
    return
  end

  local anchor = vim.fn.getpos("v")
  local cursor = vim.fn.getpos(".")
  local sel_sr = math.min(anchor[2], cursor[2]) - 1
  local sel_sc = math.min(anchor[3], cursor[3]) - 1
  local sel_er = math.max(anchor[2], cursor[2]) - 1
  local sel_ec = math.max(anchor[3], cursor[3]) - 1

  local node = vim.treesitter.get_node({ pos = { sel_sr, sel_sc } })

  while node do
    local nsr, nsc, ner, nec = node:range()
    local nec_inc = nec - 1
    local start_ok = nsr < sel_sr or (nsr == sel_sr and nsc <= sel_sc)
    local end_ok = ner > sel_er or (ner == sel_er and nec_inc >= sel_ec)
    local is_larger = nsr < sel_sr or nsc < sel_sc or ner > sel_er or nec_inc > sel_ec

    if start_ok and end_ok and is_larger then
      break
    end

    node = node:parent()
  end

  if not node then
    return
  end

  table.insert(_ts_history, node)
  _ts_apply(node)
end

function M.ts_shrink()
  table.remove(_ts_history)
  local prev = _ts_history[#_ts_history]

  if not prev then
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<Esc>", true, false, true), "x", false)
    return
  end

  _ts_apply(prev)
end

function M.move_to_start_of_word()
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  local line = vim.api.nvim_get_current_line()

  if line:sub(col + 1, col + 1):match("%w") then
    local s, _ = string.find(line:sub(1, col + 1), "%f[%w]%w*$")

    if s and s - 1 ~= col then
      vim.api.nvim_win_set_cursor(0, { row, s - 1 })
    end
  else
    local keys = vim.api.nvim_replace_termcodes("b", true, false, true)
    vim.api.nvim_feedkeys(keys, "n", false)
  end
end

function M.create_macro(opts)
  if opts.pre_fn then
    opts.pre_fn()
  end

  local expr = vim.api.nvim_replace_termcodes(opts.expr, true, false, true)
  vim.api.nvim_feedkeys(expr, "n", false)
end

function M.term_cmd(cmd)
  vim.cmd("tabnew")
  vim.cmd("LualineRenameTab " .. cmd)
  vim.cmd("terminal " .. cmd)
  vim.cmd("startinsert")
end

return M
