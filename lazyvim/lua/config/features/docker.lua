local utils = require("config.utils")
local exec_async = utils.exec_async
local term_cmd = utils.term_cmd
local parse_json_lines = utils.parse_json_lines
local HL = utils.HL
local custom_input = utils.custom_input
local cache = require("config.cache")
local M = {}

local notify_opts = { title = " Docker" }

local function format_container_ports(str)
  str = str or "N/A"
  local result = {}
  local seen = {}

  for port in str:gmatch("(%d+/tcp)") do
    if not seen[port] then
      seen[port] = true
      table.insert(result, port)
    end
  end

  local ports = table.concat(result, ", ")
  return ports
end

local open_container_picker
local open_image_picker
local containers
local images

local function container_mutate_success()
  containers.drop()
  open_container_picker()
end

local function image_mutate_success()
  images.drop()
  open_image_picker()
end

-- Runs `on_done` once after `n` commands have finished (success or failure),
-- if at least one succeeded. Returns per-command on_success/on_failure hooks.
local function once_after(n, on_done)
  local pending, any_ok = n, false

  local function finish(ok)
    any_ok = any_ok or ok
    pending = pending - 1

    if pending == 0 and any_ok then
      on_done()
    end
  end

  return function()
    finish(true)
  end, function()
    finish(false)
  end
end

local CONTAINER_FILTERS = {
  { name = "All", args = { "-a" } },
  { name = "Running", args = {} },
  { name = "Stopped", args = { "-a", "--filter", "status=exited" } },
}

-- one `docker <args> <id>` per selected container, reopening the picker once all are done
local function container_command(name, args, verb, past)
  return function(containers)
    local on_success, on_failure = once_after(#containers, container_mutate_success)

    for _, c in ipairs(containers) do
      local cmd = vim.list_extend({ "docker" }, args)
      table.insert(cmd, c.ID)

      exec_async(cmd, {
        notify = notify_opts,
        info_label = verb .. " " .. c.Names .. "...",
        success_label = past .. " " .. c.Names,
        failed_label = "Failed to " .. name .. " " .. c.Names .. ": ",
        on_success = on_success,
        on_failure = on_failure,
      })
    end
  end
end

local remove_containers = container_command("remove", { "rm", "-f" }, "Removing", "Removed")

local CONTAINER_ACTIONS = {
  {
    text = " exec",
    hl = HL.ok,
    run = function(containers)
      for _, c in ipairs(containers) do
        term_cmd("docker exec -it " .. vim.fn.shellescape(c.Names) .. " sh")
      end
    end,
  },
  {
    text = "󰦪 view logs",
    hl = HL.info,
    run = function(containers)
      for _, c in ipairs(containers) do
        term_cmd("docker logs -f --tail=100 " .. vim.fn.shellescape(c.Names))
      end
    end,
  },
  {
    text = " stats",
    hl = HL.info,
    run = function(containers)
      local names = vim.tbl_map(function(c)
        return vim.fn.shellescape(c.Names)
      end, containers)

      term_cmd("docker stats " .. table.concat(names, " "))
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
    run = function(containers)
      utils.confirm_dangerous(" 󰧧 Remove " .. #containers .. " container(s)?", function()
        remove_containers(containers)
      end)
    end,
  },
  {
    text = "✏ rename",
    hl = HL.ident,
    run = function(containers)
      local on_success, on_failure = once_after(#containers, container_mutate_success)

      for _, c in ipairs(containers) do
        custom_input("  Rename " .. c.Names .. ":", { default = c.Names }, function(new_name)
          if not new_name or new_name == "" or new_name == c.Names then
            on_failure()
            return
          end

          exec_async({ "docker", "rename", c.Names, new_name }, {
            notify = notify_opts,
            success_label = "Renamed " .. c.Names .. " → " .. new_name,
            failed_label = "Failed to rename: ",
            on_success = on_success,
            on_failure = on_failure,
          })
        end)
      end
    end,
  },
  {
    text = " inspect",
    hl = HL.info,
    run = function(containers)
      for _, c in ipairs(containers) do
        term_cmd("docker inspect " .. vim.fn.shellescape(c.Names) .. " | less")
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

  utils.system_async(cmd, notify_opts, "Failed to list containers", parse_json_lines)(callback)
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

open_container_picker = utils.cached_picker({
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
      c.Ports = format_container_ports(c.Ports)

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
    utils.action_menu(CONTAINER_ACTIONS, selected, nil, { height = 0.5 })
  end,
})

M.docker_containers = open_container_picker

-- ── Images ────────────────────────────────────────────────────────────────────

local function image_label(img)
  if img.Repository and img.Repository ~= "<none>" then
    local tag = (img.Tag and img.Tag ~= "<none>") and img.Tag or "latest"
    local labels = vim.split(img.Repository, "/")
    return labels[#labels] .. ":" .. tag
  end

  return img.ID
end

local function image_ref(img)
  if img.Repository and img.Repository ~= "<none>" then
    local tag = (img.Tag and img.Tag ~= "<none>") and img.Tag or "latest"
    return img.Repository .. ":" .. tag
  end

  return img.ID
end

local IMAGE_ACTIONS = {
  {
    text = " run (interactive)",
    hl = HL.ok,
    run = function(images)
      for _, img in ipairs(images) do
        term_cmd("docker run -it --rm " .. vim.fn.shellescape(image_ref(img)) .. " bash")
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
        title = "   Run detached · " .. image_ref(img) .. " ",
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

          table.insert(args, image_ref(img))

          exec_async(args, {
            notify = notify_opts,
            info_label = "Starting " .. image_ref(img) .. "...",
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
        local on_success, on_failure = once_after(#images, image_mutate_success)

        for _, img in ipairs(images) do
          exec_async({ "docker", "rmi", "-f", img.ID }, {
            notify = notify_opts,
            info_label = "Force removing " .. image_ref(img) .. "...",
            success_label = "Removed " .. image_ref(img),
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

      custom_input("  New tag ", { default = image_ref(img) }, function(new_tag)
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
        term_cmd("docker history " .. vim.fn.shellescape(image_ref(img)))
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
        text = string.format("%-25s %-9s %s", image_label(img), img.Size or "", img.CreatedSince or ""),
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
    local name_col = string.format("%-25s", image_label(item))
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

function M.docker_build()
  local default_tag = vim.fn.fnamemodify(vim.fn.getcwd(), ":t")

  utils.form({
    title = "   Docker build ",
    submit_label = "build",
    fields = {
      {
        key = "tag",
        icon = "",
        label = "Image tag",
        value = default_tag,
        hint = "image name[:tag]",
        required = true,
      },
      {
        key = "dockerfile",
        icon = "",
        label = "Dockerfile",
        value = "Dockerfile",
        hint = "path to Dockerfile",
        required = true,
      },
    },
    on_submit = function(d)
      term_cmd("docker build -t " .. vim.fn.shellescape(d.tag) .. " -f " .. vim.fn.shellescape(d.dockerfile) .. " .")
    end,
  })
end

local COMPOSE_UP_OPTIONS = {
  { text = "up (attached)", args = {} },
  { text = "up --detach", args = { "-d" } },
  { text = "up --build", args = { "--build" } },
  { text = "up --build --detach", args = { "--build", "-d" } },
}

local COMPOSE_DOWN_OPTIONS = {
  { text = "down", args = {} },
  { text = "down --volumes", args = { "--volumes" } },
  { text = "down --remove-orphans", args = { "--remove-orphans" } },
  { text = "down --volumes --remove-orphans", args = { "--volumes", "--remove-orphans" } },
}

local function show_compose_picker(title, options, on_select)
  utils.menu_picker(options, on_select, { title = title, width = 0.3, height = 0.25 })
end

function M.docker_compose_up()
  show_compose_picker({ { "  Compose Up", "DiagnosticOk" } }, COMPOSE_UP_OPTIONS, function(opt)
    local is_detached = vim.tbl_contains(opt.args, "-d")
    local base_args = vim.list_extend({ "docker", "compose", "up" }, opt.args)

    if is_detached then
      exec_async(base_args, {
        notify = notify_opts,
        info_label = "Running docker compose up " .. table.concat(opt.args, " ") .. "...",
        success_label = "Compose up done",
        failed_label = "Compose up failed: ",
      })
    else
      term_cmd("docker compose up " .. table.concat(opt.args, " "))
    end
  end)
end

function M.docker_compose_down()
  show_compose_picker({ { "  Compose Down", "DiagnosticWarn" } }, COMPOSE_DOWN_OPTIONS, function(opt)
    local args = vim.list_extend({ "docker", "compose", "down" }, opt.args)

    exec_async(args, {
      notify = notify_opts,
      info_label = "Running docker compose down " .. table.concat(opt.args, " ") .. "...",
      success_label = "Compose down done",
      failed_label = "Compose down failed: ",
    })
  end)
end

function M.docker_compose_logs()
  term_cmd("docker compose logs -f --tail=100")
end

local PRUNE_OPTIONS = {
  { text = "dangling images", args = { "image", "prune", "-f" }, hl = HL.warn },
  { text = "all unused images", args = { "image", "prune", "-a", "-f" }, hl = HL.err },
  { text = "stopped containers", args = { "container", "prune", "-f" }, hl = HL.warn },
  { text = "unused volumes", args = { "volume", "prune", "-f" }, hl = HL.err },
  { text = "build cache", args = { "builder", "prune", "-f" }, hl = HL.warn },
  { text = "system (all unused)", args = { "system", "prune", "-f" }, hl = HL.err },
}

function M.docker_prune()
  utils.menu_picker(PRUNE_OPTIONS, function(item)
    utils.confirm_dangerous(" 󰧧 Prune " .. item.text .. "?", function()
      term_cmd("docker " .. table.concat(item.args, " "))
    end)
  end, { title = "   Prune ", height = 0.4 })
end

function M.docker_pull()
  custom_input("  Image to pull ", {}, function(ref)
    if not ref or ref == "" then
      return
    end
    term_cmd("docker pull " .. vim.fn.shellescape(ref))
  end)
end

return M
