local editor = require("config.utils.editor")
local pickers = require("config.utils.picker")
local input = require("config.utils.input")
local forms = require("config.utils.form")
local exec = require("config.utils.exec")
local term_cmd = editor.term_cmd
local parse_json_lines = pickers.parse_json_lines
local HL = input.HL
local custom_input = input.custom_input
local mutation = require("config.utils.mutation")
local cache = require("config.cache")
local docker_logic = require("config.features.docker.utils")
local notify_opts = docker_logic.notify_opts
local container_mutate_success = require("config.features.docker.containers").mutate_success
local M = {}

local open_image_picker
local images

local function image_mutate_success()
  images.drop()
  open_image_picker()
end

local remove = {
  notify = notify_opts,
  changed = image_mutate_success,
  confirm = function(images)
    return " 󰧧 Force-remove " .. #images .. " image(s)?"
  end,
  command = function(img)
    return { "docker", "rmi", "-f", img.ID }
  end,
  info = function(img)
    return "Force removing " .. docker_logic.image_ref(img) .. "..."
  end,
  success = function(img)
    return "Removed " .. docker_logic.image_ref(img)
  end,
  failed = function()
    return "Failed to remove: "
  end,
}

local IMAGE_ACTIONS = {
  {
    text = " run (interactive)",
    hl = HL.ok,
    run = function(images)
      for _, img in ipairs(images) do
        term_cmd({ "docker", "run", "-it", "--rm", docker_logic.image_ref(img), "bash" })
      end
    end,
  },
  {
    text = " run (detached)",
    hl = HL.ok,
    run = function(images)
      local img = images[1]

      if not img then
        return
      end

      forms.form({
        title = "   Run detached · " .. docker_logic.image_ref(img) .. " ",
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

          table.insert(args, docker_logic.image_ref(img))

          mutation.apply({
            notify = notify_opts,
            changed = container_mutate_success,
            command = function()
              return args
            end,
            info = function()
              return "Starting " .. docker_logic.image_ref(img) .. "..."
            end,
            success = function()
              return "Container started"
            end,
            failed = function()
              return "Failed to start container: "
            end,
          }, { img })
        end,
      })
    end,
  },
  {
    text = " remove",
    hl = HL.err,
    run = function(images)
      mutation.apply(remove, images)
    end,
  },
  {
    text = "󰓼 tag",
    hl = HL.ident,
    run = function(images)
      local img = images[1]

      if not img then
        return
      end

      custom_input("  New tag ", { default = docker_logic.image_ref(img) }, function(new_tag)
        if not new_tag or new_tag == "" then
          return
        end

        mutation.apply({
          notify = notify_opts,
          changed = image_mutate_success,
          command = function()
            return { "docker", "tag", img.ID, new_tag }
          end,
          success = function()
            return "Tagged as " .. new_tag
          end,
          failed = function()
            return "Failed to tag: "
          end,
        }, { img })
      end)
    end,
  },
  {
    text = " inspect",
    hl = HL.info,
    run = function(images)
      for _, img in ipairs(images) do
        term_cmd({ "docker", "inspect", img.ID }, { pager = "less" })
      end
    end,
  },
  {
    text = "󰋚 history",
    hl = HL.info,
    run = function(images)
      for _, img in ipairs(images) do
        term_cmd({ "docker", "history", docker_logic.image_ref(img) })
      end
    end,
  },
}

images = cache.resource({
  name = "docker.images",
  ttl = 100000,
  fetch = exec.system_async(
    { "docker", "images", "--format", "{{json .}}" },
    notify_opts,
    "Failed to list images",
    parse_json_lines
  ),
})

local function image_preview(img)
  return table.concat({
    "ID:           " .. img.ID,
    "Repository:   " .. img.Repository,
    "Tag:          " .. img.Tag,
    "Size:         " .. img.Size,
    "Date:         " .. img.CreatedSince .. " (" .. img.CreatedAt .. ")",
  }, "\n")
end

open_image_picker = pickers.cached_picker({
  name = "images",
  notify = notify_opts,
  resource = images,
  title = "   Images",
  layout = { width = 0.8, preview = true },
  multi = true,
  items = function(images)
    local items = {}

    for _, img in ipairs(images) do
      img.Repository = img.Repository or "N/A"
      img.Tag = img.Tag or "N/A"
      img.Size = img.Size or "N/A"

      table.insert(items, {
        text = string.format("%-25s %-9s %s", docker_logic.image_label(img), img.Size or "", img.CreatedSince or ""),
        ID = img.ID,
        Repository = img.Repository,
        Tag = img.Tag,
        Size = img.Size,
        CreatedSince = img.CreatedSince,
        CreatedAt = img.CreatedAt,
        preview = { text = image_preview(img), ft = "yaml" },
      })
    end

    return items
  end,
  format = function(item, _)
    local name_col = string.format("%-25s", docker_logic.image_label(item))
    local size_col = string.format("%-9s", item.Size or "")
    local date_col = item.CreatedSince or ""
    return {
      { name_col, "Function" },
      { size_col, "Text" },
      { date_col, "Text" },
    }
  end,
  on_confirm = function(selected)
    pickers.action_menu(IMAGE_ACTIONS, selected, nil, { height = 0.5 })
  end,
})

M.docker_images = open_image_picker

return M
