-- One container as the resource list shows it: its row, its preview and the row's colours.
local M = {}

local STATE_HL = {
  running = "DiagnosticOk",
  created = "DiagnosticInfo",
  restarting = "DiagnosticWarn",
  paused = "DiagnosticWarn",
  exited = "Comment",
  removing = "DiagnosticError",
  dead = "DiagnosticError",
}

--- The TCP ports, each once: docker lists one for every address it is bound to.
local function short_ports(str)
  local result, seen = {}, {}

  for port in (str or ""):gmatch("(%d+/tcp)") do
    if not seen[port] then
      seen[port] = true
      table.insert(result, port)
    end
  end

  return table.concat(result, ", ")
end

local function preview(c)
  return table.concat({
    "ID:          " .. c.ID,
    "Name:        " .. c.Names,
    "Image:       " .. c.Image,
    "Size:        " .. c.Size,
    "Status:      " .. c.Status,
    "State:       " .. c.State,
    "Ports:       " .. c.Ports,
    "Date:        " .. c.RunningFor .. " (" .. c.CreatedAt .. ")",
  }, "\n")
end

---@param record table as `docker ps` answers; cached, so left alone
function M.item(record)
  local item = vim.tbl_extend("force", record, {
    Size = vim.split(record.Size or "", " ")[1] or "",
    Ports = short_ports(record.Ports),
  })

  item.text = string.format("%-28s %-9s %s", item.Names or item.ID, item.Size, item.Status or "")
  item.preview = { text = preview(item), ft = "yaml" }

  return item
end

function M.format(item)
  return {
    { string.format("%-28s", item.Names or item.ID), STATE_HL[item.State] or "Comment" },
    { string.format("%-9s", item.Size or ""), "Text" },
    { item.Status or "", "Text" },
  }
end

return M
