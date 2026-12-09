local utils = require("config.utils")
local exec_async = utils.exec_async
local term_cmd = utils.term_cmd
local custom_layout = utils.custom_layout
local picker_selection = utils.picker_selection
local parse_json_lines = utils.parse_json_lines
local HL = utils.HL
local custom_input = utils.custom_input
local make_refresh_action = utils.make_refresh_action
local cache = require("config.cache")
local snacks = require("snacks")
local M = {}

local notify_opts = utils.notifier(" Docker")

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

local function container_mutate_success()
  cache.evict_pattern("docker.containers")
  open_container_picker()
end

local function image_mutate_success()
  cache.evict_pattern("docker.images")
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

local function notify_fetch_failed()
  -- failed fetches are negatively cached for 60s, so say so instead of silently returning
  vim.notify("No data (fetch failed, retry in up to 60s)", vim.log.levels.WARN, notify_opts)
end

local CONTAINER_FILTERS = {
  { name = "All", args = { "-a" } },
  { name = "Running", args = {} },
  { name = "Stopped", args = { "-a", "--filter", "status=exited" } },
}

local CONTAINER_ACTIONS = {
  { text = " exec", key = "exec_bash", hl = HL.ok },
  { text = "󰦪 view logs", key = "view_logs", hl = HL.info },
  { text = " stats", key = "stats", hl = HL.info },
  { text = " stop", key = "stop", hl = HL.warn },
  { text = " start", key = "start", hl = HL.ok },
  { text = " restart", key = "restart", hl = HL.warn },
  { text = "󰏤 pause", key = "pause", hl = HL.warn },
  { text = " unpause", key = "unpause", hl = HL.ok },
  { text = " remove", key = "remove", hl = HL.err },
  { text = "✏ rename", key = "rename", hl = HL.ident },
  { text = " inspect", key = "inspect", hl = HL.info },
  { text = " copy name", key = "copy_name", hl = HL.info },
}

local CONTAINER_CMD_ACTIONS = {
  stop = { args = { "stop" }, verb = "Stopping", past = "Stopped" },
  start = { args = { "start" }, verb = "Starting", past = "Started" },
  restart = { args = { "restart" }, verb = "Restarting", past = "Restarted" },
  pause = { args = { "pause" }, verb = "Pausing", past = "Paused" },
  unpause = { args = { "unpause" }, verb = "Unpausing", past = "Unpaused" },
  remove = { args = { "rm", "-f" }, verb = "Removing", past = "Removed" },
}

local function run_container_action(action_key, containers)
  local def = CONTAINER_CMD_ACTIONS[action_key]

  if def then
    local function run_all()
      local on_success, on_failure = once_after(#containers, container_mutate_success)

      for _, c in ipairs(containers) do
        local args = vim.list_extend({ "docker" }, def.args)
        table.insert(args, c.ID)

        exec_async(args, {
          notify = notify_opts,
          info_label = def.verb .. " " .. c.Names .. "...",
          success_label = def.past .. " " .. c.Names,
          failed_label = "Failed to " .. action_key .. " " .. c.Names .. ": ",
          on_success = on_success,
          on_failure = on_failure,
        })
      end
    end

    if action_key == "remove" then
      utils.confirm_dangerous(" 󰧧 Remove " .. #containers .. " container(s)?", run_all)
    else
      run_all()
    end

    return
  end

  if action_key == "exec_bash" then
    for _, c in ipairs(containers) do
      term_cmd("docker exec -it " .. vim.fn.shellescape(c.Names) .. " sh")
    end
  elseif action_key == "view_logs" then
    for _, c in ipairs(containers) do
      term_cmd("docker logs -f --tail=100 " .. vim.fn.shellescape(c.Names))
    end
  elseif action_key == "stats" then
    local names = vim.tbl_map(function(c)
      return vim.fn.shellescape(c.Names)
    end, containers)

    term_cmd("docker stats " .. table.concat(names, " "))
  elseif action_key == "inspect" then
    for _, c in ipairs(containers) do
      term_cmd("docker inspect " .. vim.fn.shellescape(c.Names) .. " | less")
    end
  elseif action_key == "rename" then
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
  elseif action_key == "copy_name" then
    local names = vim.tbl_map(function(c)
      return c.Names
    end, containers)
    local joined = table.concat(names, "\n")
    vim.fn.setreg("+", joined)
    vim.notify("Copied: " .. joined, vim.log.levels.INFO, notify_opts)
  end
end

local function fetch_containers_raw(filter_args, callback)
  local cmd = vim.list_extend({ "docker", "ps", "--format", "{{json .}}" }, filter_args)

  utils.system_async(cmd, notify_opts, "Failed to list containers", parse_json_lines)(callback)
end

local function container_cache_key(f)
  return "docker.containers." .. table.concat(f.args, "_")
end

local _container_fetchers = cache.wrap_filters(CONTAINER_FILTERS, 30000, container_cache_key, function(f)
  return function(cb)
    fetch_containers_raw(f.args, cb)
  end
end)

local function get_containers(f, callback)
  _container_fetchers[container_cache_key(f)](callback)
end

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

open_container_picker = function(filter_idx)
  filter_idx = filter_idx or 1
  local f = CONTAINER_FILTERS[filter_idx]
  if not cache.is_cached(container_cache_key(f)) then
    vim.notify("Loading containers...", vim.log.levels.INFO, notify_opts)
  end

  local items = {}

  local function populate_items(containers)
    items = {}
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
  end

  get_containers(f, function(containers)
    if not containers then
      notify_fetch_failed()
      return
    end

    populate_items(containers)

    snacks.picker.pick({
      finder = function()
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
      preview = "preview",
      layout = custom_layout({
        title = { { "  Containers · " .. f.name, "DiagnosticInfo" } },
        width = 0.8,
        preview_ratio = 0.5,
        preview = true,
      }),
      multi = { "confirm" },
      actions = {
        cycle_filter = function(picker)
          local next_idx = filter_idx % #CONTAINER_FILTERS + 1
          picker:close()

          vim.schedule(function()
            open_container_picker(next_idx)
          end)
        end,
        refresh = make_refresh_action(function()
          cache.invalidate_pattern("docker.containers")
        end, function(cb)
          get_containers(f, cb)
        end, populate_items),
      },
      win = {
        input = {
          keys = {
            ["<Tab>"] = { "select_and_clear", mode = { "i", "n" } },
            ["<C-o>"] = { "cycle_filter", mode = { "i", "n" }, desc = "Cycle filter" },
            ["<C-k>"] = { "refresh", mode = { "i", "n" }, desc = "Refresh containers" },
          },
        },
      },
      confirm = function(picker)
        local selected = picker_selection(picker)
        picker:close()

        if not selected or #selected == 0 then
          return
        end

        vim.schedule(function()
          utils.action_menu(CONTAINER_ACTIONS, selected, run_container_action, { height = 0.5 })
        end)
      end,
    })
  end)
end

function M.docker_containers()
  open_container_picker()
end

-- ── Images ────────────────────────────────────────────────────────────────────

local IMAGE_ACTIONS = {
  { text = " run (interactive)", key = "run_interactive", hl = HL.ok },
  { text = " run (detached)", key = "run_detached", hl = HL.ok },
  { text = " remove", key = "remove_force", hl = HL.err },
  { text = "󰓼 tag", key = "tag", hl = HL.ident },
  { text = " inspect", key = "inspect", hl = HL.info },
  { text = "󰋚 history", key = "history", hl = HL.info },
}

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

local function run_image_action(action_key, images)
  if action_key == "run_interactive" then
    for _, img in ipairs(images) do
      term_cmd("docker run -it --rm " .. vim.fn.shellescape(image_ref(img)) .. " bash")
    end
  elseif action_key == "run_detached" then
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
  elseif action_key == "remove_force" then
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
  elseif action_key == "tag" then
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
  elseif action_key == "inspect" then
    for _, img in ipairs(images) do
      term_cmd("docker inspect " .. vim.fn.shellescape(img.ID) .. " | less")
    end
  elseif action_key == "history" then
    for _, img in ipairs(images) do
      term_cmd("docker history " .. vim.fn.shellescape(image_ref(img)))
    end
  end
end

local get_images = cache.wrap(
  "docker.images",
  100000,
  utils.system_async(
    { "docker", "images", "--format", "{{json .}}" },
    notify_opts,
    "Failed to list images",
    parse_json_lines
  )
)

local function image_preview(img)
  return table.concat({
    "ID:           " .. img.ID,
    "Repository:   " .. img.Repository,
    "Tag:          " .. img.Tag,
    "Size:         " .. img.Size,
    "Date:         " .. img.CreatedSince .. " (" .. img.CreatedAt .. ")",
  }, "\n")
end

open_image_picker = function()
  if not cache.is_cached("docker.images") then
    vim.notify("Loading images...", vim.log.levels.INFO, notify_opts)
  end

  local items = {}

  local function populate_items(images)
    items = {}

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
  end

  get_images(function(images)
    if not images then
      notify_fetch_failed()
      return
    end

    populate_items(images)

    snacks.picker.pick({
      finder = function()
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
      preview = "preview",
      layout = custom_layout({
        title = { { "   Images", "DiagnosticInfo" } },
        width = 0.8,
        preview = true,
      }),
      multi = { "confirm" },
      actions = {
        refresh = make_refresh_action(function()
          cache.invalidate("docker.images")
        end, get_images, populate_items),
      },
      win = {
        input = {
          keys = {
            ["<Tab>"] = { "select_and_clear", mode = { "i", "n" } },
            ["<C-k>"] = { "refresh", mode = { "i", "n" }, desc = "Refresh images" },
          },
        },
      },
      confirm = function(picker)
        local selected = picker_selection(picker)
        picker:close()

        if not selected or #selected == 0 then
          return
        end

        vim.schedule(function()
          utils.action_menu(IMAGE_ACTIONS, selected, run_image_action, { height = 0.5 })
        end)
      end,
    })
  end)
end

function M.docker_images()
  open_image_picker()
end

function M.docker_build()
  local default_tag = vim.fn.fnamemodify(vim.fn.getcwd(), ":t")

  utils.form({
    title = "   Docker build ",
    submit_label = "build",
    fields = {
      { key = "tag", icon = "", label = "Image tag", value = default_tag, hint = "image name[:tag]", required = true },
      { key = "dockerfile", icon = "", label = "Dockerfile", value = "Dockerfile", hint = "path to Dockerfile", required = true },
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
