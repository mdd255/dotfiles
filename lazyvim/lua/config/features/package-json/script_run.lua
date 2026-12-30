-- A script run: one run of a package.json script in a project, with its command, its place in the history
-- and its output.
local layout = require("config.utils.layout")
local exec = require("config.utils.exec")
local history = require("config.features.package-json.history")

local notify_opts = require("config.features.package-json.project").notify_opts

local M = {}

local function run_cmd(pm, script, args)
  if args ~= "" then
    local s = vim.fn.shellescape(script)
    local base = pm == "yarn" and ("yarn " .. s) or (pm .. " run " .. s)
    -- pnpm and bun hand a literal "--" on to the script, npm needs it
    local separator = (pm == "pnpm" or pm == "bun") and " " or " -- "
    return { "sh", "-c", base .. separator .. args }
  end

  return pm == "yarn" and { "yarn", script } or { pm, "run", script }
end

local function run_label(script, args)
  return script .. (args ~= "" and (" -- " .. args) or "")
end

local _last_output = nil
local _last_win = nil

local function make_output_win(title, lines)
  local width = layout.flex_picker_size({ width = 0.95 }).width
  local height = math.min(math.floor(vim.o.lines * 0.9), #lines + 2)

  -- loaded when something is shown: this module is read on every FileType
  _last_win = require("snacks").win({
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

--- What to show for a running command: the label, else the shell line, else the argv.
local function describe(cmd, label)
  return label or (cmd[1] == "sh" and cmd[2] == "-c" and cmd[3]) or table.concat(cmd, " ")
end

local _run_seq = 0

local function run_with_output(root, cmd, title, label)
  _run_seq = _run_seq + 1
  local notif_id = "pkgjson_run_" .. _run_seq

  local snacks = require("snacks")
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

local LONG_RUNNING = { dev = true, start = true, serve = true, watch = true, preview = true }

--- Whether the script is one that keeps running, going by its name (`dev`, `build:watch`) or `--watch`.
local function keeps_running(script, args)
  if args:find("--watch", 1, true) then
    return true
  end

  return vim.iter(vim.split(script, "[:%-_]")):any(function(part)
    return LONG_RUNNING[part] == true
  end)
end

local function start(project, script, args)
  local title = project.manager .. " run " .. script
  local cmd = run_cmd(project.manager, script, args)

  -- the output window only shows once the command has exited
  if keeps_running(script, args) then
    require("config.utils.editor").term_cmd(cmd, { cwd = project.root })
    return
  end

  run_with_output(project.root, cmd, title, run_label(script, args))
end

--- Run a script and remember that it ran.
---@param project PkgProject
function M.run(project, script, args)
  history.record(project.root, script, args)
  start(project, script, args)
end

--- Run the last one again. False when nothing was run yet.
---@param project PkgProject
function M.rerun(project)
  local script, args = history.last_run(project.root)

  if not script then
    return false
  end

  start(project, script, args)

  return true
end

--- The project's script names, most recently run first.
---@param project PkgProject
function M.scripts(project)
  local items = vim.tbl_map(function(name)
    return { name = name }
  end, project:scripts())

  history.sort_scripts(items, history.script_order(project.root))

  return vim.tbl_map(function(item)
    return item.name
  end, items)
end

--- Args the script was run with, most recent first.
---@param project PkgProject
function M.past_args(project, script)
  return history.past_args(project.root, script)
end

return M
