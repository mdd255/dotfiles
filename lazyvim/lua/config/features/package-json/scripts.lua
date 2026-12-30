local forms = require("config.utils.form")

local project = require("config.features.package-json.project")
local notify_opts = project.notify_opts

local M = {}

function M.pick_scripts()
  local current = project.current()

  if not current then
    return
  end

  local pkg = current:package()

  if not pkg or not pkg.scripts or next(pkg.scripts) == nil then
    vim.notify("No scripts in package.json", vim.log.levels.WARN, notify_opts)
    return
  end

  local names = current:scripts()

  forms.form({
    title = "   Run script · " .. current.manager .. " ",
    submit_label = "run",
    notify_title = notify_opts.title,
    fields = {
      {
        key = "script",
        icon = "",
        label = "Script",
        hint = "<Tab> to choose script",
        required = true,
        items = function(cb)
          cb(vim.tbl_map(function(name)
            return { word = name }
          end, names))
        end,
      },
      {
        key = "args",
        icon = "",
        label = "Args",
        hint = "extra args (optional, <Tab> for history)",
        kind = "text",
        depends = { "script" },
        items = function(cb, data)
          cb(current:past_args(data.script or ""))
        end,
      },
    },
    on_submit = function(d)
      current:run(d.script, d.args)
    end,
  })
end

function M.rerun_last()
  local current = project.current()

  if current and not current:rerun() then
    vim.notify("No script run yet", vim.log.levels.WARN, notify_opts)
  end
end

return M
