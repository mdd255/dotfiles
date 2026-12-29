local pickers = require("config.utils.picker")
local mutation = require("config.utils.mutation")

local packages_logic = require("config.features.package-json.utils")
local project = require("config.features.package-json.project")
local notify_opts = project.notify_opts
local read_json = project.read_json
local get_pkg_manager = project.get_pkg_manager
local require_root = project.require_root

local M = {}

local function open_url(url)
  if vim.ui.open then
    vim.ui.open(url)
  else
    local opener = vim.fn.has("mac") == 1 and "open" or "xdg-open"
    vim.fn.jobstart({ opener, url }, { detach = true })
  end

  vim.notify("Opening " .. url, vim.log.levels.INFO, notify_opts)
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

    local reopen = function()
      open_packages_picker(root)
    end

    mutation.mutator(notify_opts, reopen)(packages_logic.mutate_cmd(pm, action_key, names), {
      info_label = verb .. " " .. table.concat(names, ", ") .. "...",
      success_label = action_key .. " done: " .. table.concat(names, ", "),
      failed_label = "Failed to " .. action_key .. ": ",
      cwd = root,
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

  local items = project.dependencies(root, pkg)

  if #items == 0 then
    vim.notify("No dependencies found", vim.log.levels.WARN, notify_opts)
    return
  end

  local pm = get_pkg_manager(root)

  for _, p in ipairs(items) do
    p.text = string.format("%-32s %-14s", p.name, p.version)
    p.preview = { text = package_preview(p), ft = "yaml" }
  end

  pickers.menu_picker(items, function(selected)
    pickers.action_menu(PACKAGE_ACTIONS, selected, function(key, packages)
      run_package_action(key, packages, root, pm)
    end)
  end, {
    format = function(item, _)
      return {
        { string.format("%-55s ", item.name), item.is_dev and "Comment" or "Function" },
        { string.format("%-14s ", item.version), "Text" },
      }
    end,
    preview = "preview",
    layout = {
      title = { { string.format(" Packages · %s · %d deps", pm, #items), "DiagnosticInfo" } },
      width = 0.8,
      preview = true,
      preview_ratio = 0.5,
    },
    multi = true,
  })
end

function M.pick_packages()
  open_packages_picker()
end

return M
