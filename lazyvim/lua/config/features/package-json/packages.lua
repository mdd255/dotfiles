local pickers = require("config.utils.picker")

local project = require("config.features.package-json.project")
local notify_opts = project.notify_opts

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

local function run_package_action(action_key, packages, current, reopen)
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

    current:change(action_key, names, reopen)
  end
end

--- The dependencies as rows, or nil with the reason already said.
local function load_items(current)
  if not current:package() then
    vim.notify("Cannot parse package.json", vim.log.levels.ERROR, notify_opts)
    return
  end

  local items = current:dependencies()

  if #items == 0 then
    vim.notify("No dependencies found", vim.log.levels.WARN, notify_opts)
    return
  end

  for _, p in ipairs(items) do
    p.text = string.format("%-32s %-14s", p.name, p.version)
    p.preview = { text = package_preview(p), ft = "yaml" }
  end

  return items
end

local function packages_list(current)
  return pickers.resource_list({
    name = "packages",
    notify = notify_opts,
    source = {
      load = function(_, on_data, on_fail)
        local items = load_items(current)

        if items then
          on_data(items)
        else
          on_fail()
        end
      end,
      -- read from disk on every load: nothing to forget
      refresh = function() end,
    },
    title = function(items)
      return { { string.format(" Packages · %s · %d deps", current.manager, #items), "DiagnosticInfo" } }
    end,
    layout = { width = 0.8, preview = true, preview_ratio = 0.5 },
    multi = true,
    items = function(items)
      return items
    end,
    format = function(item, _)
      return {
        { string.format("%-55s ", item.name), item.is_dev and "Comment" or "Function" },
        { string.format("%-14s ", item.version), "Text" },
      }
    end,
    on_confirm = function(selected, reopen)
      pickers.action_menu(PACKAGE_ACTIONS, selected, function(key, packages)
        run_package_action(key, packages, current, reopen)
      end)
    end,
  })
end

function M.pick_packages()
  local current = project.current()

  if current then
    packages_list(current)()
  end
end

return M
