local M = {}

function M.move_to_start_of_word()
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  local line = vim.api.nvim_get_current_line()

  if line:sub(col + 1, col + 1):match("[%w_]") then
    local s, _ = string.find(line:sub(1, col + 1), "%f[%w_][%w_]*$")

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

local function quote(arg)
  -- plain words stay bare: readable as a tab title, and a command name can still be an alias
  if arg:match("^[%w_./:=@,+-]+$") then
    return arg
  end

  return vim.fn.shellescape(arg)
end

--- Run a command in a terminal in a new tab. Arguments reach the program as they are.
---@param argv string[]
---@param opts? { cwd?: string, pager?: string, on_exit?: fun() } pager: pipe all output into this
function M.term_cmd(argv, opts)
  local cmd = table.concat(vim.tbl_map(quote, argv), " ")

  if opts and opts.pager then
    cmd = cmd .. " 2>&1 | " .. opts.pager
  end

  vim.cmd("tabnew")
  -- not the command of the same name, which quotes its argument badly
  vim.fn.LualineRenameTab(cmd)
  -- not `:terminal`, which expands % and # in the command, quoted or not
  vim.fn.jobstart(cmd, {
    term = true,
    cwd = opts and opts.cwd,
    on_exit = opts and opts.on_exit and function()
      opts.on_exit()
    end,
  })
  vim.cmd("startinsert")
end

return M
