local utils = require("config.utils")

local packages_logic = require("config.features.package-json.utils")
local project = require("config.features.package-json.project")
local notify_opts = project.notify_opts
local read_json = project.read_json
local get_pkg_manager = project.get_pkg_manager
local require_root = project.require_root

local history = require("config.features.package-json.history")
local load_history = history.load_history
local get_history = history.get_history
local add_to_history = history.add_to_history
local add_to_script_order = history.add_to_script_order
local get_script_order = history.get_script_order
local record_run = history.record_run

local run_with_output = require("config.features.package-json.output").run_with_output

local M = {}

local function run_script(root, pm, script, args)
  local label = packages_logic.run_label(script, args)
  run_with_output(root, packages_logic.run_cmd(pm, script, args), pm .. " run " .. script, label)
end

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

return M
