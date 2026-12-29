local exec = require("config.utils.exec")
local editor = require("config.utils.editor")
local pickers = require("config.utils.picker")
local input = require("config.utils.input")
local exec_async = exec.exec_async
local term_cmd = editor.term_cmd
local parse_json_lines = pickers.parse_json_lines
local HL = input.HL
local custom_input = input.custom_input
local mutation = require("config.utils.mutation")
local cache = require("config.cache")
local docker_logic = require("config.features.docker.utils")
local notify_opts = docker_logic.notify_opts
local M = {}

local open_container_picker
local containers

local function container_mutate_success()
  containers.drop()
  open_container_picker()
end

local CONTAINER_FILTERS = {
  { name = "All", args = { "-a" } },
  { name = "Running", args = {} },
  { name = "Stopped", args = { "-a", "--filter", "status=exited" } },
}

-- one `docker <args> <id>` per selected container, reopening the picker once all are done
local function container_command(name, args, verb, past, confirm)
  local command = {
    notify = notify_opts,
    changed = container_mutate_success,
    confirm = confirm,
    command = function(c)
      local cmd = vim.list_extend({ "docker" }, args)
      table.insert(cmd, c.ID)
      return cmd
    end,
    info = function(c)
      return verb .. " " .. c.Names .. "..."
    end,
    success = function(c)
      return past .. " " .. c.Names
    end,
    failed = function(c)
      return "Failed to " .. name .. " " .. c.Names .. ": "
    end,
  }

  return function(containers)
    mutation.apply(command, containers)
  end
end

local rename = {
  notify = notify_opts,
  changed = container_mutate_success,
  ask = function(c, reply)
    local function skip()
      reply(nil)
    end

    custom_input("  Rename " .. c.Names .. ":", { default = c.Names, on_cancel = skip }, function(new_name)
      if not new_name or new_name == "" or new_name == c.Names then
        skip()
        return
      end

      reply(new_name)
    end)
  end,
  command = function(c, new_name)
    return { "docker", "rename", c.Names, new_name }
  end,
  success = function(c, new_name)
    return "Renamed " .. c.Names .. " → " .. new_name
  end,
  failed = function()
    return "Failed to rename: "
  end,
}

local CONTAINER_ACTIONS = {
  {
    text = " exec",
    hl = HL.ok,
    run = function(containers)
      for _, c in ipairs(containers) do
        term_cmd({ "docker", "exec", "-it", c.Names, "sh" })
      end
    end,
  },
  {
    text = "󰦪 view logs",
    hl = HL.info,
    run = function(containers)
      for _, c in ipairs(containers) do
        term_cmd({ "docker", "logs", "-f", "--tail=100", c.Names })
      end
    end,
  },
  {
    text = " stats",
    hl = HL.info,
    run = function(containers)
      local names = vim.tbl_map(function(c)
        return c.Names
      end, containers)

      term_cmd(vim.list_extend({ "docker", "stats" }, names))
    end,
  },
  { text = " stop", hl = HL.warn, run = container_command("stop", { "stop" }, "Stopping", "Stopped") },
  { text = " start", hl = HL.ok, run = container_command("start", { "start" }, "Starting", "Started") },
  { text = " restart", hl = HL.warn, run = container_command("restart", { "restart" }, "Restarting", "Restarted") },
  { text = "󰏤 pause", hl = HL.warn, run = container_command("pause", { "pause" }, "Pausing", "Paused") },
  { text = " unpause", hl = HL.ok, run = container_command("unpause", { "unpause" }, "Unpausing", "Unpaused") },
  {
    text = " remove",
    hl = HL.err,
    run = container_command("remove", { "rm", "-f" }, "Removing", "Removed", function(containers)
      return " 󰧧 Remove " .. #containers .. " container(s)?"
    end),
  },
  {
    text = "✏ rename",
    hl = HL.ident,
    run = function(containers)
      mutation.apply(rename, containers)
    end,
  },
  {
    text = " inspect",
    hl = HL.info,
    run = function(containers)
      for _, c in ipairs(containers) do
        term_cmd({ "docker", "inspect", c.Names }, { pager = "less" })
      end
    end,
  },
  {
    text = " copy name",
    hl = HL.info,
    run = function(containers)
      local names = vim.tbl_map(function(c)
        return c.Names
      end, containers)
      local joined = table.concat(names, "\n")
      vim.fn.setreg("+", joined)
      vim.notify("Copied: " .. joined, vim.log.levels.INFO, notify_opts)
    end,
  },
}

local function fetch_containers_raw(filter_args, callback)
  local cmd = vim.list_extend({ "docker", "ps", "--format", "{{json .}}" }, filter_args)

  exec.system_async(cmd, notify_opts, "Failed to list containers", parse_json_lines)(callback)
end

containers = cache.resource({
  name = "docker.containers",
  ttl = 30000,
  key = function(f)
    return table.concat(f.args, "_")
  end,
  fetch = function(callback, _, f)
    fetch_containers_raw(f.args, callback)
  end,
})

local function container_preview(c)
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

open_container_picker = pickers.cached_picker({
  name = "containers",
  notify = notify_opts,
  resource = containers,
  filters = CONTAINER_FILTERS,
  title = "  Containers",
  layout = { width = 0.8, preview = true, preview_ratio = 0.5 },
  multi = true,
  items = function(containers)
    local items = {}

    for _, c in ipairs(containers) do
      c.Size = vim.split(c.Size or "", " ")[1] or ""
      c.Ports = docker_logic.format_ports(c.Ports)

      table.insert(items, {
        text = string.format("%-28s %-9s %s", c.Names or c.ID, c.Size, c.Status or ""),
        Names = c.Names,
        ID = c.ID,
        Image = c.Image,
        State = c.State,
        Status = c.Status,
        Ports = c.Ports,
        RunningFor = c.RunningFor,
        CreatedAt = c.CreatedAt,
        Size = c.Size,
        preview = { text = container_preview(c), ft = "yaml" },
      })
    end

    return items
  end,
  format = function(item, _)
    local state_hl = ({
      running = "DiagnosticOk",
      created = "DiagnosticInfo",
      restarting = "DiagnosticWarn",
      paused = "DiagnosticWarn",
      exited = "Comment",
      removing = "DiagnosticError",
      dead = "DiagnosticError",
    })[item.State] or "Comment"

    local name_col = string.format("%-28s", item.Names or item.ID)
    local size_col = string.format("%-9s", item.Size or "")
    local status_col = item.Status or ""

    return {
      { name_col, state_hl },
      { size_col, "Text" },
      { status_col, "Text" },
    }
  end,
  on_confirm = function(selected)
    pickers.action_menu(CONTAINER_ACTIONS, selected, nil, { height = 0.5 })
  end,
})

M.docker_containers = open_container_picker

M.mutate_success = container_mutate_success

return M
