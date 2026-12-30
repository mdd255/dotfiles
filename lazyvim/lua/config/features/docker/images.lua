local item_actions = require("config.utils.item_actions")
local pickers = require("config.utils.picker")
local item_source = require("config.utils.item_source")
local input = require("config.utils.input")
local forms = require("config.utils.form")
local HL = input.HL
local change = require("config.features.docker.change")
local containers = require("config.features.docker.containers")
local images = change.images
local image = require("config.features.docker.image")
local notify_opts = change.notify_opts
local M = {}

local function run_detached(img)
  forms.form({
    title = "   Run detached · " .. image.ref(img) .. " ",
    submit_label = "run",
    fields = {
      { key = "name", icon = "", label = "Name", hint = "container name (optional)" },
      { key = "ports", icon = "", label = "Ports", hint = "e.g. 8080:80 (optional)" },
    },
    on_submit = function(d)
      local args = { "docker", "run", "-d" }

      if d.name ~= "" then
        vim.list_extend(args, { "--name", d.name })
      end

      if d.ports ~= "" then
        vim.list_extend(args, { "-p", d.ports })
      end

      table.insert(args, image.ref(img))

      change.run("containers", args, {
        info_label = "Starting " .. image.ref(img) .. "...",
        success_label = "Container started",
        failed_label = "Failed to start container: ",
        reopen = containers.docker_containers,
      })
    end,
  })
end

--- See config/utils/item_actions.lua for what an action is.
local IMAGE_ACTIONS = {
  {
    text = " run (interactive)",
    hl = HL.ok,
    terminal = true,
    kind = "containers",
    argv = function(img)
      return { "docker", "run", "-it", "--rm", image.ref(img), "sh" }
    end,
  },
  { text = " run (detached)", hl = HL.ok, takes = "one", run = run_detached },
  {
    text = " remove",
    hl = HL.err,
    confirm = function(images)
      return " 󰧧 Force-remove " .. #images .. " image(s)?"
    end,
    argv = function(img)
      -- not the id: that would remove every tag the image has
      return { "docker", "rmi", "-f", image.ref(img) }
    end,
    info = function(img)
      return "Force removing " .. image.ref(img) .. "..."
    end,
    success = function(img)
      return "Removed " .. image.ref(img)
    end,
    failed = function()
      return "Failed to remove: "
    end,
  },
  {
    text = "󰓼 tag",
    hl = HL.ident,
    takes = "one",
    ask = {
      prompt = "  New tag ",
      default = function(img)
        return image.ref(img)
      end,
    },
    argv = function(img, new_tag)
      return { "docker", "tag", img.ID, new_tag }
    end,
    success = function(_, new_tag)
      return "Tagged as " .. new_tag
    end,
    failed = function()
      return "Failed to tag: "
    end,
  },
  {
    text = " inspect",
    hl = HL.info,
    terminal = { pager = "less" },
    argv = function(img)
      return { "docker", "inspect", img.ID }
    end,
  },
  {
    text = "󰋚 history",
    hl = HL.info,
    terminal = true,
    argv = function(img)
      return { "docker", "history", image.ref(img) }
    end,
  },
}

local filter_form = pickers.field_filters(" Image filters ", {
  {
    key = "repository",
    label = "Repository",
    items = item_source.distinct(images, "Repository"),
    match = pickers.contains("Repository"),
  },
  {
    key = "tag",
    label = "Tag",
    items = item_source.distinct(images, "Tag"),
    match = pickers.contains("Tag"),
  },
})

M.docker_images = pickers.resource_list({
  name = "images",
  notify = notify_opts,
  source = pickers.cached(images),
  filter_form = filter_form,
  title = "   Images",
  layout = { width = 0.8, preview = true },
  multi = true,
  items = function(images)
    return vim.tbl_map(image.item, images)
  end,
  format = image.format,
  on_confirm = function(selected, reopen)
    item_actions.menu(IMAGE_ACTIONS, selected, change.actions("images", reopen), { height = 0.5 })
  end,
})

return M
