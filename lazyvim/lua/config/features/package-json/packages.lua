local item_actions = require("config.utils.item_actions")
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

--- What can be done with picked packages of `current`, see config/utils/item_actions.lua.
local function package_actions(current)
  local function names(packages)
    return table.concat(
      vim.tbl_map(function(p)
        return p.name
      end, packages),
      ", "
    )
  end

  --- One command over everything picked.
  local function change(text, action, verb, confirm)
    return {
      text = text,
      takes = "all",
      confirm = confirm,
      argv = function(packages)
        return current:command(
          action,
          vim.tbl_map(function(p)
            return p.name
          end, packages)
        )
      end,
      info = function(packages)
        return verb .. " " .. names(packages) .. "..."
      end,
      success = function(packages)
        return action .. " done: " .. names(packages)
      end,
      failed = function()
        return "Failed to " .. action .. ": "
      end,
    }
  end

  return {
    {
      text = "󰊯 open on npm",
      run = function(p)
        open_url("https://www.npmjs.com/package/" .. p.name)
      end,
    },
    change("󰚰 update", "update", "Updating"),
    change(" uninstall", "uninstall", "Uninstalling", function(packages)
      return " 󰧧 Uninstall " .. #packages .. " package(s)?"
    end),
    {
      text = " homepage",
      run = function(p)
        if p.homepage then
          open_url((p.homepage:gsub("^git%+", ""):gsub("%.git$", "")))
        else
          vim.notify("No homepage for " .. p.name, vim.log.levels.WARN, notify_opts)
        end
      end,
    },
  }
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

local forms = {} -- project root -> its filter form, so the typed values stay with the project

local function filter_form(current)
  forms[current.root] = forms[current.root]
    or pickers.field_filters(" Package filters ", {
      {
        key = "name",
        label = "Name",
        -- the listed project: the form's own buffer says nothing about where it is
        items = function(callback)
          callback(vim.tbl_map(function(p)
            return p.name
          end, current:dependencies()))
        end,
        match = pickers.contains("name"),
      },
      {
        key = "type",
        label = "Type",
        kind = "choice",
        items = { "dependency", "devDependency" },
        match = function(item, value)
          return (item.is_dev and "devdependency" or "dependency") == value:lower()
        end,
      },
    })

  return forms[current.root]
end

local function packages_list(current)
  return pickers.resource_list({
    name = "packages",
    filter_form = filter_form(current),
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
      rereads = true, -- from disk
    },
    title = function(items, shown)
      local count = #shown == #items and tostring(#items) or (#shown .. "/" .. #items)

      return { { string.format(" Packages · %s · %s deps", current.manager, count), "DiagnosticInfo" } }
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
      item_actions.menu(package_actions(current), selected, current:actions(reopen))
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
