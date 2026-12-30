local editor = require("config.utils.editor")
local pickers = require("config.utils.picker")
local input = require("config.utils.input")
local forms = require("config.utils.form")
local term_cmd = editor.term_cmd
local HL = input.HL
local custom_input = input.custom_input
local mutation = require("config.utils.mutation")
local change = require("config.features.docker.change")
local containers = require("config.features.docker.containers")
local images = require("config.features.docker.resources").images
local image = require("config.features.docker.image")
local docker_logic = require("config.features.docker.utils")
local notify_opts = docker_logic.notify_opts
local M = {}

local remove = {
  notify = notify_opts,
  confirm = function(images)
    return " 󰧧 Force-remove " .. #images .. " image(s)?"
  end,
  command = function(img)
    return { "docker", "rmi", "-f", img.ID }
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
}

local IMAGE_ACTIONS = {
  {
    text = " run (interactive)",
    hl = HL.ok,
    run = function(ctx)
      local images = ctx.picked
      for _, img in ipairs(images) do
        term_cmd({ "docker", "run", "-it", "--rm", image.ref(img), "bash" })
      end
    end,
  },
  {
    text = " run (detached)",
    hl = HL.ok,
    run = function(ctx)
      local images = ctx.picked
      local img = images[1]

      if not img then
        return
      end

      forms.form({
        title = "   Run detached · " .. image.ref(img) .. " ",
        submit_label = "run",
        fields = {
          { key = "name", icon = "", label = "Name", hint = "container name (optional)" },
          { key = "ports", icon = "", label = "Ports", hint = "e.g. 8080:80 (optional)" },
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
    end,
  },
  {
    text = " remove",
    hl = HL.err,
    run = function(ctx)
      local images = ctx.picked
      mutation.apply(vim.tbl_extend("error", remove, { changed = change.changed("images", ctx.reopen) }), images)
    end,
  },
  {
    text = "󰓼 tag",
    hl = HL.ident,
    run = function(ctx)
      local images = ctx.picked
      local img = images[1]

      if not img then
        return
      end

      custom_input("  New tag ", { default = image.ref(img) }, function(new_tag)
        if not new_tag or new_tag == "" then
          return
        end

        change.run("images", { "docker", "tag", img.ID, new_tag }, {
          success_label = "Tagged as " .. new_tag,
          failed_label = "Failed to tag: ",
          reopen = ctx.reopen,
        })
      end)
    end,
  },
  {
    text = " inspect",
    hl = HL.info,
    run = function(ctx)
      local images = ctx.picked
      for _, img in ipairs(images) do
        term_cmd({ "docker", "inspect", img.ID }, { pager = "less" })
      end
    end,
  },
  {
    text = "󰋚 history",
    hl = HL.info,
    run = function(ctx)
      local images = ctx.picked
      for _, img in ipairs(images) do
        term_cmd({ "docker", "history", image.ref(img) })
      end
    end,
  },
}

M.docker_images = pickers.resource_list({
  name = "images",
  notify = notify_opts,
  source = pickers.cached(images),
  title = "   Images",
  layout = { width = 0.8, preview = true },
  multi = true,
  items = function(images)
    return vim.tbl_map(image.item, images)
  end,
  format = image.format,
  on_confirm = function(selected, reopen)
    pickers.action_menu(IMAGE_ACTIONS, { picked = selected, reopen = reopen }, nil, { height = 0.5 })
  end,
})

return M
