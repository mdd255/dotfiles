local editor = require("config.utils.editor")
local pickers = require("config.utils.picker")
local input = require("config.utils.input")
local term_cmd = editor.term_cmd
local HL = input.HL
local custom_input = input.custom_input
local mutation = require("config.utils.mutation")
local change = require("config.features.docker.change")
local containers = require("config.features.docker.resources").containers
local container = require("config.features.docker.container")
local docker_logic = require("config.features.docker.utils")
local notify_opts = docker_logic.notify_opts
local M = {}

local CONTAINER_FILTERS = {
  { name = "All", args = { "-a" } },
  { name = "Running", args = {} },
  { name = "Stopped", args = { "-a", "--filter", "status=exited" } },
}

local function apply(command, ctx)
  local changed = change.changed("containers", ctx.reopen)
  mutation.apply(vim.tbl_extend("error", command, { changed = changed }), ctx.picked)
end

-- one `docker <args> <id>` per selected container, reopening the picker once all are done
local function container_command(name, args, verb, past, confirm)
  local command = {
    notify = notify_opts,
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

  return function(ctx)
    apply(command, ctx)
  end
end

local rename = {
  notify = notify_opts,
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
    run = function(ctx)
      local containers = ctx.picked
      for _, c in ipairs(containers) do
        term_cmd({ "docker", "exec", "-it", c.Names, "sh" })
      end
    end,
  },
  {
    text = "󰦪 view logs",
    hl = HL.info,
    run = function(ctx)
      local containers = ctx.picked
      for _, c in ipairs(containers) do
        term_cmd({ "docker", "logs", "-f", "--tail=100", c.Names })
      end
    end,
  },
  {
    text = " stats",
    hl = HL.info,
    run = function(ctx)
      local containers = ctx.picked
      local names = vim.tbl_map(function(c)
        return c.Names
      end, containers)

      term_cmd(vim.list_extend({ "docker", "stats" }, names))
    end,
  },
  { text = " stop", hl = HL.warn, run = container_command("stop", { "stop" }, "Stopping", "Stopped") },
  { text = " start", hl = HL.ok, run = container_command("start", { "start" }, "Starting", "Started") },
  {
    text = " restart",
    hl = HL.warn,
    run = container_command("restart", { "restart" }, "Restarting", "Restarted"),
  },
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
    run = function(ctx)
      apply(rename, ctx)
    end,
  },
  {
    text = " inspect",
    hl = HL.info,
    run = function(ctx)
      local containers = ctx.picked
      for _, c in ipairs(containers) do
        term_cmd({ "docker", "inspect", c.Names }, { pager = "less" })
      end
    end,
  },
  {
    text = " copy name",
    hl = HL.info,
    run = function(ctx)
      local containers = ctx.picked
      local names = vim.tbl_map(function(c)
        return c.Names
      end, containers)
      local joined = table.concat(names, "\n")
      vim.fn.setreg("+", joined)
      vim.notify("Copied: " .. joined, vim.log.levels.INFO, notify_opts)
    end,
  },
}

M.docker_containers = pickers.resource_list({
  name = "containers",
  notify = notify_opts,
  source = pickers.cached(containers),
  filters = CONTAINER_FILTERS,
  title = "  Containers",
  layout = { width = 0.8, preview = true, preview_ratio = 0.5 },
  multi = true,
  items = function(containers)
    return vim.tbl_map(container.item, containers)
  end,
  format = container.format,
  on_confirm = function(selected, reopen)
    pickers.action_menu(CONTAINER_ACTIONS, { picked = selected, reopen = reopen }, nil, { height = 0.5 })
  end,
})

return M
