local utils = require("config.utils")
local exec_async = utils.exec_async
local custom_layout = utils.custom_layout
local flex_picker_size = utils.flex_picker_size
local picker_selection = utils.picker_selection
local snacks = require("snacks")

local packages_logic = require("config.features.package-json.utils")

local M = {}

local notify_opts = { title = " Package.json" }
local HISTORY_FILE = vim.fn.stdpath("data") .. "/pkgjson_args_history.json"
local MAX_HISTORY = 20

-- ── Utilities ───────────────────────────────────────────────────────────────

---@param buf? integer  buffer whose file locates package.json (default: current)
local function find_pkg_root(buf)
  local name = vim.api.nvim_buf_get_name(buf or 0)
  local base = name ~= "" and vim.fn.fnamemodify(name, ":p:h") or "."
  local path = vim.fn.findfile("package.json", base .. ";")

  if path == "" then
    return nil
  end

  return vim.fn.fnamemodify(path, ":p:h")
end

local function read_json(path)
  local f = io.open(path, "r")

  if not f then
    return nil
  end

  local content = f:read("*a")
  f:close()
  local ok, data = pcall(vim.json.decode, content)

  if not ok then
    vim.notify("Failed to parse JSON: " .. path, vim.log.levels.DEBUG, notify_opts)
    return nil
  end

  return data
end

local function get_pkg_manager(root)
  if vim.fn.filereadable(root .. "/yarn.lock") == 1 then
    return "yarn"
  end

  if vim.fn.filereadable(root .. "/pnpm-lock.yaml") == 1 then
    return "pnpm"
  end

  return "npm"
end

local function open_url(url)
  if vim.ui.open then
    vim.ui.open(url)
  else
    local opener = vim.fn.has("mac") == 1 and "open" or "xdg-open"
    vim.fn.jobstart({ opener, url }, { detach = true })
  end

  vim.notify("Opening " .. url, vim.log.levels.INFO, notify_opts)
end

-- ── Args history ──────────────────────────────────────────────────────────────

local function load_history()
  return read_json(HISTORY_FILE) or {}
end

local function save_history(h)
  local f = io.open(HISTORY_FILE, "w")

  if f then
    f:write(vim.json.encode(h))
    f:close()
  end
end

local function get_history(key)
  return load_history()[key] or {}
end

local function add_to_history(key, args)
  if args == "" then
    return
  end

  local h = load_history()
  h[key] = h[key] or {}

  packages_logic.push_history(h[key], args, MAX_HISTORY)

  save_history(h)
end

local function add_to_script_order(root, script)
  add_to_history(root .. "|__script_order__", script)
end

local function get_script_order(root)
  return get_history(root .. "|__script_order__")
end

local function record_run(root, script, args)
  local h = load_history()
  packages_logic.record_run(h, root, script, args)
  save_history(h)
end

-- ── Output popup ────────────────────────────────────────────────────────────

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

local _run_seq = 0

local function run_with_output(root, cmd, title, label)
  _run_seq = _run_seq + 1
  local notif_id = "pkgjson_run_" .. _run_seq

  local display = packages_logic.describe(cmd, label)

  snacks.notifier.notify(" " .. display, "info", {
    id = notif_id,
    timeout = false,
    title = notify_opts.title,
  })

  utils.run(cmd, { cwd = root, text = true }, function(res)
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

local function require_root()
  local root = find_pkg_root()

  if not root then
    vim.notify("No package.json found", vim.log.levels.WARN, notify_opts)
  end

  return root
end

local function run_script(root, pm, script, args)
  local label = packages_logic.run_label(script, args)
  run_with_output(root, packages_logic.run_cmd(pm, script, args), pm .. " run " .. script, label)
end

-- ── Packages ──────────────────────────────────────────────────────────────────

local open_packages_picker

local function yq(v)
  v = tostring(v == nil and "—" or v)
  v = v:gsub("\\", "\\\\"):gsub('"', '\\"')
  return '"' .. v .. '"'
end

local function package_preview(p)
  return table.concat({
    "Name:         " .. yq(p.name),
    "Spec:         " .. yq(p.spec),
    "Installed:    " .. yq(p.version),
    "Type:         " .. yq(p.is_dev and "devDependency" or "dependency"),
    "License:      " .. yq(p.license or "—"),
    "Description:  " .. yq(p.description ~= "" and p.description or "—"),
    "Homepage:     " .. yq(p.homepage or "—"),
    "Npm:          " .. yq("https://www.npmjs.com/package/" .. p.name),
  }, "\n")
end

local PACKAGE_ACTIONS = {
  { text = "󰊯 open on npm", key = "npm" },
  { text = "󰚰 update", key = "update" },
  { text = " uninstall", key = "uninstall" },
  { text = " homepage", key = "homepage" },
}

local function run_package_action(action_key, packages, root, pm)
  if action_key == "npm" then
    for _, p in ipairs(packages) do
      open_url("https://www.npmjs.com/package/" .. p.name)
    end
  elseif action_key == "homepage" then
    for _, p in ipairs(packages) do
      if p.homepage then
        open_url((p.homepage:gsub("^git%+", ""):gsub("%.git$", "")))
      else
        vim.notify("No homepage for " .. p.name, vim.log.levels.WARN, notify_opts)
      end
    end
  elseif action_key == "uninstall" or action_key == "update" then
    local names = vim.tbl_map(function(p)
      return p.name
    end, packages)

    local verb = action_key == "uninstall" and "Uninstalling" or "Updating"

    exec_async(packages_logic.mutate_cmd(pm, action_key, names), {
      notify = notify_opts,
      info_label = verb .. " " .. table.concat(names, ", ") .. "...",
      success_label = action_key .. " done: " .. table.concat(names, ", "),
      failed_label = "Failed to " .. action_key .. ": ",
      cwd = root,
      on_success = function()
        open_packages_picker(root)
      end,
    })
  end
end

---@param root string? project to show, default: the one of the current buffer
open_packages_picker = function(root)
  root = root or require_root()

  if not root then
    return
  end

  local pkg = read_json(root .. "/package.json")

  if not pkg then
    vim.notify("Cannot parse package.json", vim.log.levels.ERROR, notify_opts)
    return
  end

  local items = {}

  local function collect(deps, is_dev)
    for name, spec in pairs(deps or {}) do
      local info = read_json(root .. "/node_modules/" .. name .. "/package.json")
      local repo = info and info.repository

      local homepage = (info and info.homepage)
        or (type(repo) == "string" and repo)
        or (type(repo) == "table" and repo.url)
        or nil

      table.insert(items, {
        name = name,
        spec = spec,
        version = info and info.version or "—",
        description = info and info.description or "",
        license = type(info and info.license) == "string" and info.license or "—",
        homepage = homepage,
        is_dev = is_dev,
      })
    end
  end

  collect(pkg.dependencies, false)
  collect(pkg.devDependencies, true)

  if #items == 0 then
    vim.notify("No dependencies found", vim.log.levels.WARN, notify_opts)
    return
  end

  table.sort(items, function(a, b)
    if a.is_dev ~= b.is_dev then
      return not a.is_dev
    end

    return a.name < b.name
  end)

  local pm = get_pkg_manager(root)

  for _, p in ipairs(items) do
    p.text = string.format("%-32s %-14s", p.name, p.version)
    p.preview = { text = package_preview(p), ft = "yaml" }
  end

  snacks.picker.pick({
    finder = function()
      return items
    end,
    format = function(item, _)
      return {
        { string.format("%-55s ", item.name), item.is_dev and "Comment" or "Function" },
        { string.format("%-14s ", item.version), "Text" },
      }
    end,
    preview = "preview",
    layout = custom_layout({
      title = { { string.format(" Packages · %s · %d deps", pm, #items), "DiagnosticInfo" } },
      width = 0.8,
      preview = true,
      preview_ratio = 0.5,
    }),
    multi = { "confirm" },
    win = {
      input = {
        keys = {
          ["<Tab>"] = { "select_and_clear", mode = { "i", "n" } },
        },
      },
    },
    confirm = function(picker)
      local selected = picker_selection(picker)
      picker:close()

      if #selected == 0 then
        return
      end

      vim.schedule(function()
        utils.action_menu(PACKAGE_ACTIONS, selected, function(key, packages)
          run_package_action(key, packages, root, pm)
        end)
      end)
    end,
  })
end

function M.pick_packages()
  open_packages_picker()
end

-- ── Scripts ─────────────────────────────────────────────────────────────────

function M.pick_scripts()
  local root = require_root()

  if not root then
    return
  end

  local pkg = read_json(root .. "/package.json")

  if not pkg or not pkg.scripts or next(pkg.scripts) == nil then
    vim.notify("No scripts in package.json", vim.log.levels.WARN, notify_opts)
    return
  end

  local pm = get_pkg_manager(root)
  local items = {}

  for name in pairs(pkg.scripts) do
    table.insert(items, { name = name })
  end

  local order = get_script_order(root)
  packages_logic.sort_scripts(items, order)

  utils.form({
    title = "   Run script · " .. pm .. " ",
    submit_label = "run",
    notify_title = notify_opts.title,
    fields = {
      {
        key = "script",
        icon = "",
        label = "Script",
        hint = "<Tab> to choose script",
        required = true,
        items = function(cb)
          cb(vim.tbl_map(function(i)
            return { word = i.name }
          end, items))
        end,
      },
      {
        key = "args",
        icon = "",
        label = "Args",
        hint = "extra args (optional, <Tab> for history)",
        items = function(cb, data)
          cb(get_history(root .. "|" .. (data.script or "")))
        end,
      },
    },
    on_submit = function(d)
      if not pkg.scripts[d.script] then
        vim.notify("Unknown script: " .. d.script, vim.log.levels.WARN, notify_opts)
        return
      end

      add_to_history(root .. "|" .. d.script, d.args)
      add_to_script_order(root, d.script)
      record_run(root, d.script, d.args)

      run_script(root, pm, d.script, d.args)
    end,
  })
end

function M.rerun_last()
  local root = require_root()

  if not root then
    return
  end

  local script, args = packages_logic.last_run(load_history(), root)

  if not script then
    vim.notify("No script run yet", vim.log.levels.WARN, notify_opts)
    return
  end

  local pm = get_pkg_manager(root)
  run_script(root, pm, script, args)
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

-- ── Setup ─────────────────────────────────────────────────────────────────────

--- Set buffer-local npm keymaps on `buf` if its file sits under a package.json.
--- Called from the FileType autocmd in config/autocmds.lua.
---@param buf integer
function M.attach(buf)
  if not find_pkg_root(buf) then
    return
  end

  local opts = { buffer = buf, silent = true }
  vim.keymap.set("n", "<Leader>pp", M.pick_packages, vim.tbl_extend("force", opts, { desc = "npm: packages" }))
  vim.keymap.set("n", "<Leader>ps", M.pick_scripts, vim.tbl_extend("force", opts, { desc = "npm: scripts" }))
  vim.keymap.set("n", "<Leader>po", M.rerun_last, vim.tbl_extend("force", opts, { desc = "npm: rerun last" }))
  vim.keymap.set("n", "<Leader>pl", M.toggle_output, vim.tbl_extend("force", opts, { desc = "npm: toggle output" }))
end

return M
