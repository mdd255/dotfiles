local input = require("config.utils.input")
local item_actions = require("config.utils.item_actions")
local pickers = require("config.utils.picker")
local HL = input.HL
local M = {}

local notify_opts = { title = "󰼷 LSP" }

local function client_preview(client)
  return table.concat({
    "Name:        " .. client.name,
    "ID:          " .. client.id,
    "PID:         " .. (client.pid or "N/A"),
    "Root:        " .. (client.root_dir or "N/A"),
    "Attached to: " .. vim.inspect(client.attached_buffers),
  }, "\n")
end

--- See config/utils/item_actions.lua for what an action is.
local LSP_ACTIONS = {
  {
    text = " stop",
    hl = HL.warn,
    run = function(item)
      local client = vim.lsp.get_client_by_id(item.id)

      if client then
        client:stop(true)
        vim.notify("Stopped LSP " .. item.name, vim.log.levels.INFO, notify_opts)
      end
    end,
  },
  {
    text = "󰦛 restart",
    hl = HL.warn,
    takes = "all",
    run = function(clients)
      -- :lsp restart works per config name, so restart each name once
      local seen = {}

      for _, item in ipairs(clients) do
        if not seen[item.name] then
          seen[item.name] = true
          vim.cmd("lsp restart " .. item.name)
          vim.notify("Restarted LSP " .. item.name, vim.log.levels.INFO, notify_opts)
        end
      end
    end,
  },
}

function M.lsp_clients()
  local clients = vim.lsp.get_clients()
  local items = {}

  if #clients == 0 then
    vim.notify("No active LSP clients", vim.log.levels.INFO, notify_opts)
    return
  end

  for _, client in ipairs(clients) do
    table.insert(items, {
      text = string.format("%-20s %s", client.name, client.root_dir or "N/A"),
      name = client.name,
      id = client.id,
      pid = client.pid,
      root_dir = client.root_dir,
      attached_buffers = client.attached_buffers,
      preview = { text = client_preview(client), ft = "yaml" },
    })
  end

  pickers.menu_picker(items, function(selected)
    item_actions.menu(LSP_ACTIONS, selected, { notify = notify_opts }, { height = 0.25 })
  end, {
    format = function(item, _)
      local name_col = string.format("%-20s", item.name)

      return {
        { name_col, "Function" },
      }
    end,
    preview = "preview",
    title = { { "󰼷 LSP Clients", "DiagnosticInfo" } },
    width = 0.55,
    preview_ratio = 0.7,
    show_preview = true,
    multi = true,
  })
end

return M
