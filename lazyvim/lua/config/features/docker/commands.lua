local exec = require("config.utils.exec")
local editor = require("config.utils.editor")
local input = require("config.utils.input")
local forms = require("config.utils.form")
local pickers = require("config.utils.picker")
local exec_async = exec.exec_async
local term_cmd = editor.term_cmd
local HL = input.HL
local custom_input = input.custom_input
local docker_logic = require("config.features.docker.utils")
local change = require("config.features.docker.change")
local notify_opts = docker_logic.notify_opts
local M = {}

function M.docker_build()
  local default_tag = vim.fn.fnamemodify(vim.fn.getcwd(), ":t")

  forms.form({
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
      change.terminal("images", { "docker", "build", "-t", d.tag, "-f", d.dockerfile, "." })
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
  pickers.menu_picker(options, on_select, { title = title, width = 0.3, height = 0.25 })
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
        on_success = change.changed("both"),
        on_failure = change.changed("both"), -- it may have got partway
      })
    else
      change.terminal("both", base_args)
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
      on_success = change.changed("containers"),
      on_failure = change.changed("containers"),
    })
  end)
end

function M.docker_compose_logs()
  term_cmd({ "docker", "compose", "logs", "-f", "--tail=100" })
end

local PRUNE_OPTIONS = {
  { text = "dangling images", stale = "images", args = { "image", "prune", "-f" }, hl = HL.warn },
  { text = "all unused images", stale = "images", args = { "image", "prune", "-a", "-f" }, hl = HL.err },
  { text = "stopped containers", stale = "containers", args = { "container", "prune", "-f" }, hl = HL.warn },
  { text = "unused volumes", args = { "volume", "prune", "-f" }, hl = HL.err },
  { text = "build cache", args = { "builder", "prune", "-f" }, hl = HL.warn },
  { text = "system (all unused)", stale = "both", args = { "system", "prune", "-f" }, hl = HL.err },
}

function M.docker_prune()
  pickers.menu_picker(PRUNE_OPTIONS, function(item)
    input.confirm_dangerous(" 󰧧 Prune " .. item.text .. "?", function()
      local cmd = vim.list_extend({ "docker" }, item.args)

      -- volumes and the build cache show in neither list
      if item.stale then
        change.terminal(item.stale, cmd)
      else
        term_cmd(cmd)
      end
    end)
  end, { title = "   Prune ", height = 0.4 })
end

function M.docker_pull()
  custom_input("  Image to pull ", {}, function(ref)
    if not ref or ref == "" then
      return
    end
    change.terminal("images", { "docker", "pull", ref })
  end)
end

return M
