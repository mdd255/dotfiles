local input = require("config.utils.input")
local pickers = require("config.utils.picker")
local HL = input.HL
local M = {}

local notify_opts = { title = "󰼷 LSP" }

local LSP_ACTIONS = {
  { text = " stop", key = "stop", hl = HL.warn },
  { text = "󰦛 restart", key = "restart", hl = HL.warn },
}

local function client_preview(client)
  return table.concat({
    "Name:        " .. client.name,
    "ID:          " .. client.id,
    "PID:         " .. (client.pid or "N/A"),
    "Root:        " .. (client.root_dir or "N/A"),
    "Attached to: " .. vim.inspect(client.attached_buffers),
  }, "\n")
end

local function run_lsp_action(action_key, clients)
  if action_key == "stop" then
    for _, item in ipairs(clients) do
      local client = vim.lsp.get_client_by_id(item.id)

      if client then
        client:stop(true)
        vim.notify("Stopped LSP " .. item.name, vim.log.levels.INFO, notify_opts)
      end
    end
  elseif action_key == "restart" then
    -- :lsp restart works per config name, so restart each name once
    local seen = {}

    for _, item in ipairs(clients) do
      if not seen[item.name] then
        seen[item.name] = true
        vim.cmd("lsp restart " .. item.name)
        vim.notify("Restarted LSP " .. item.name, vim.log.levels.INFO, notify_opts)
      end
    end
  end
end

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
    pickers.action_menu(LSP_ACTIONS, selected, run_lsp_action, { height = 0.25 })
  end, {
    format = function(item, _)
      local name_col = string.format("%-20s", item.name)

      return {
        { name_col, "Function" },
      }
    end,
    preview = "preview",
    layout = {
      title = { { "󰼷 LSP Clients", "DiagnosticInfo" } },
      width = 0.55,
      preview_ratio = 0.7,
      preview = true,
    },
    multi = true,
  })
end

return M
