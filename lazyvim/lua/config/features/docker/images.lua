local utils = require("config.utils")
local exec_async = utils.exec_async
local term_cmd = utils.term_cmd
local parse_json_lines = utils.parse_json_lines
local HL = utils.HL
local custom_input = utils.custom_input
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

local IMAGE_ACTIONS = {
  {
    text = " run (interactive)",
    hl = HL.ok,
    run = function(images)
      for _, img in ipairs(images) do
        term_cmd("docker run -it --rm " .. vim.fn.shellescape(docker_logic.image_ref(img)) .. " bash")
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

      utils.form({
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

          exec_async(args, {
            notify = notify_opts,
            info_label = "Starting " .. docker_logic.image_ref(img) .. "...",
            success_label = "Container started",
            failed_label = "Failed to start container: ",
            on_success = container_mutate_success,
          })
        end,
      })
    end,
  },
  {
    text = " remove",
    hl = HL.err,
    run = function(images)
      utils.confirm_dangerous(" 󰧧 Force-remove " .. #images .. " image(s)?", function()
        local on_success, on_failure = docker_logic.once_after(#images, image_mutate_success)

        for _, img in ipairs(images) do
          exec_async({ "docker", "rmi", "-f", img.ID }, {
            notify = notify_opts,
            info_label = "Force removing " .. docker_logic.image_ref(img) .. "...",
            success_label = "Removed " .. docker_logic.image_ref(img),
            failed_label = "Failed to remove: ",
            on_success = on_success,
            on_failure = on_failure,
          })
        end
      end)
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

        exec_async({ "docker", "tag", img.ID, new_tag }, {
          notify = notify_opts,
          success_label = "Tagged as " .. new_tag,
          failed_label = "Failed to tag: ",
          on_success = image_mutate_success,
        })
      end)
    end,
  },
  {
    text = " inspect",
    hl = HL.info,
    run = function(images)
      for _, img in ipairs(images) do
        term_cmd("docker inspect " .. vim.fn.shellescape(img.ID) .. " | less")
      end
    end,
  },
  {
    text = "󰋚 history",
    hl = HL.info,
    run = function(images)
      for _, img in ipairs(images) do
        term_cmd("docker history " .. vim.fn.shellescape(docker_logic.image_ref(img)))
      end
    end,
  },
}

images = cache.resource({
  name = "docker.images",
  ttl = 100000,
  fetch = utils.system_async(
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

open_image_picker = utils.cached_picker({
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
    utils.action_menu(IMAGE_ACTIONS, selected, nil, { height = 0.5 })
  end,
})

M.docker_images = open_image_picker

return M
