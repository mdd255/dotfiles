-- Runs a command and shows its output in a popup.

local layout = require("config.utils.layout")
local exec = require("config.utils.exec")
local flex_picker_size = layout.flex_picker_size
local snacks = require("snacks")

local project = require("config.features.package-json.project")
local notify_opts = project.notify_opts

local M = {}

local _last_output = nil
local _last_win = nil

local function make_output_win(title, lines)
  local width = flex_picker_size({ width = 0.95 }).width
  local height = math.min(math.floor(vim.o.lines * 0.9), #lines + 2)

  _last_win = snacks.win({
    title = " " .. title .. " ",
    title_pos = "center",
    ft = "log",
    text = lines,
    width = width,
    height = height,
    border = "rounded",
    wo = { wrap = true, cursorline = false, number = false },
    keys = {
      q = "close",
      ["<Esc>"] = "close",
    },
  })
end

local function show_output(title, lines)
  if #lines == 0 then
    lines = { "(no output)" }
  end
  _last_output = { title = title, lines = lines }
  if _last_win and _last_win.win and vim.api.nvim_win_is_valid(_last_win.win) then
    _last_win:close()
  end
  make_output_win(title, lines)
end

-- ── Async command runner (with output popup) ──────────────────────────────────

--- What to show for a running command: the label, else the shell line, else the argv.
local function describe(cmd, label)
  return label or (cmd[1] == "sh" and cmd[2] == "-c" and cmd[3]) or table.concat(cmd, " ")
end

local _run_seq = 0

local function run_with_output(root, cmd, title, label)
  _run_seq = _run_seq + 1
  local notif_id = "pkgjson_run_" .. _run_seq

  local display = describe(cmd, label)

  snacks.notifier.notify(" " .. display, "info", {
    id = notif_id,
    timeout = false,
    title = notify_opts.title,
  })

  exec.run(cmd, { cwd = root, text = true }, function(res)
    local lines = {}

    for _, chunk in ipairs({ res.stdout, res.stderr }) do
      if chunk and chunk ~= "" then
        vim.list_extend(lines, vim.split(chunk:gsub("\27%[[%d;]*m", ""), "\n", { trimempty = true }))
      end
    end

    snacks.notifier.hide(notif_id)
    show_output(title .. "  [exit:" .. res.code .. "]", lines)
  end)
end

function M.toggle_output()
  if not _last_output then
    vim.notify("No output yet", vim.log.levels.WARN, notify_opts)
    return
  end

  if _last_win and _last_win.win and vim.api.nvim_win_is_valid(_last_win.win) then
    _last_win:close()
    _last_win = nil
  else
    make_output_win(_last_output.title, _last_output.lines)
  end
end

M.run_with_output = run_with_output

return M
