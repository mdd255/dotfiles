local item_actions = require("config.utils.item_actions")
local pickers = require("config.utils.picker")
local item_source = require("config.utils.item_source")
local input = require("config.utils.input")
local HL = input.HL
local change = require("config.features.docker.change")
local containers = change.containers
local container = require("config.features.docker.container")
local notify_opts = change.notify_opts
local M = {}

local CONTAINER_FILTERS = {
  { name = "All", args = { "-a" } },
  { name = "Running", args = {} },
  { name = "Stopped", args = { "-a", "--filter", "status=exited" } },
}

--- `docker <args> <id>` per picked container.
local function container_command(entry, name, args, verb, past)
  return vim.tbl_extend("error", entry, {
    argv = function(c)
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
  })
end

local function names(containers)
  return vim.tbl_map(function(c)
    return c.Names
  end, containers)
end

--- See config/utils/item_actions.lua for what an action is.
local CONTAINER_ACTIONS = {
  {
    text = " exec",
    hl = HL.ok,
    terminal = true,
    argv = function(c)
      return { "docker", "exec", "-it", c.Names, "sh" }
    end,
  },
  {
    text = "󰦪 view logs",
    hl = HL.info,
    terminal = true,
    argv = function(c)
      return { "docker", "logs", "-f", "--tail=100", c.Names }
    end,
  },
  {
    text = " stats",
    hl = HL.info,
    takes = "all",
    terminal = true,
    argv = function(containers)
      return vim.list_extend({ "docker", "stats" }, names(containers))
    end,
  },
  container_command({ text = " stop", hl = HL.warn }, "stop", { "stop" }, "Stopping", "Stopped"),
  container_command({ text = " start", hl = HL.ok }, "start", { "start" }, "Starting", "Started"),
  container_command({ text = " restart", hl = HL.warn }, "restart", { "restart" }, "Restarting", "Restarted"),
  container_command({ text = "󰏤 pause", hl = HL.warn }, "pause", { "pause" }, "Pausing", "Paused"),
  container_command({ text = " unpause", hl = HL.ok }, "unpause", { "unpause" }, "Unpausing", "Unpaused"),
  container_command({
    text = " remove",
    hl = HL.err,
    confirm = function(containers)
      return " 󰧧 Remove " .. #containers .. " container(s)?"
    end,
  }, "remove", { "rm", "-f" }, "Removing", "Removed"),
  {
    text = "✏ rename",
    hl = HL.ident,
    ask = {
      prompt = function(c)
        return "  Rename " .. c.Names .. ":"
      end,
      default = function(c)
        return c.Names
      end,
      skip_unchanged = true,
    },
    argv = function(c, new_name)
      return { "docker", "rename", c.Names, new_name }
    end,
    success = function(c, new_name)
      return "Renamed " .. c.Names .. " → " .. new_name
    end,
    failed = function()
      return "Failed to rename: "
    end,
  },
  {
    text = " inspect",
    hl = HL.info,
    terminal = { pager = "less" },
    argv = function(c)
      return { "docker", "inspect", c.Names }
    end,
  },
  {
    text = " copy name",
    hl = HL.info,
    takes = "all",
    run = function(containers)
      local joined = table.concat(names(containers), "\n")
      vim.fn.setreg("+", joined)
      vim.notify("Copied: " .. joined, vim.log.levels.INFO, notify_opts)
    end,
  },
}

local filter_form = pickers.field_filters(" Container filters ", {
  {
    key = "name",
    label = "Name",
    items = item_source.distinct(containers, "Names", { args = { "-a" } }),
    match = pickers.contains("Names"),
  },
  {
    key = "image",
    label = "Image",
    items = item_source.distinct(containers, "Image", { args = { "-a" } }),
    match = pickers.contains("Image"),
  },
})

M.docker_containers = pickers.resource_list({
  name = "containers",
  notify = notify_opts,
  source = pickers.cached(containers),
  filters = CONTAINER_FILTERS,
  filter_form = filter_form,
  title = "  Containers",
  layout = { width = 0.8, preview = true, preview_ratio = 0.5 },
  multi = true,
  items = function(containers)
    return vim.tbl_map(container.item, containers)
  end,
  format = container.format,
  on_confirm = function(selected, reopen)
    item_actions.menu(CONTAINER_ACTIONS, selected, change.actions("containers", reopen), { height = 0.5 })
  end,
})

return M
