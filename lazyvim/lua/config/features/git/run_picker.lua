-- The workflow run picker, what can be done with a run, and dispatching a workflow.
local cache = require("config.cache")
local input = require("config.utils.input")
local pickers = require("config.utils.picker")
local repo_gh = require("config.features.git.repo_gh")
local run_data = require("config.features.git.run_data")
local record_actions = require("config.features.git.record_actions")
local HL = input.HL
local custom_input = input.custom_input
local M = {}

local CACHE_TTL_MS = 300000

local notify_opts = { title = " GH Actions" }

local RUN_FILTERS = {
  { name = "Recent", status = nil },
  { name = "Running", status = "in_progress" },
  { name = "Failed", status = "failure" },
}

--- `gh run <words...> <id>`
local function run_cmd(...)
  local words = { ... }

  return function(run)
    local argv = vim.list_extend({ "gh", "run" }, words)
    argv[#argv + 1] = run.id
    return argv
  end
end

local run_menu = record_actions.menu("runs", {
  id = function(run)
    return run.databaseId
  end,
  title = function(run)
    return "(" .. (run.workflowName or "") .. ")"
  end,
  actions = {
    {
      text = "󰑓 re-run",
      hl = HL.ok,
      argv = run_cmd("rerun"),
      info = "Re-running ",
      success = "Re-run triggered: ",
      failed = "Failed to re-run: ",
    },
    {
      text = "󰑓 re-run failed jobs",
      hl = HL.warn,
      argv = run_cmd("rerun", "--failed"),
      info = "Re-running failed jobs for ",
      success = "Re-run failed jobs triggered: ",
      failed = "Failed to re-run failed jobs: ",
    },
    {
      text = " view log",
      hl = HL.info,
      run = function(run)
        run.repo.terminal({ "gh", "run", "view", run.id, "--log" }, { pager = "less -R" })
      end,
    },
    {
      text = " view log (failed)",
      hl = HL.info,
      run = function(run)
        run.repo.terminal({ "gh", "run", "view", run.id, "--log-failed" }, { pager = "less -R" })
      end,
    },
    {
      text = " watch live",
      hl = HL.info,
      run = function(run)
        run.repo.terminal({ "gh", "run", "watch", run.id })
      end,
    },
    {
      text = "󰹪 view jobs",
      hl = HL.info,
      run = function(run)
        run.repo.terminal({ "gh", "run", "view", run.id }, { pager = "less" })
      end,
    },
    {
      text = "󰊯 open in browser",
      hl = HL.info,
      run = function(run)
        run.repo.run({ "gh", "run", "view", run.id, "--web" }, {
          notify = notify_opts,
          suppress_notify = true,
          failed_label = "Failed to open browser: ",
        })
      end,
    },
    {
      text = " copy URL",
      hl = HL.info,
      run = function(run)
        if run.url and run.url ~= "" then
          vim.fn.setreg("+", run.url)
          vim.notify("Copied: " .. run.url, vim.log.levels.INFO, notify_opts)
        else
          vim.notify("No URL for this run", vim.log.levels.WARN, notify_opts)
        end
      end,
    },
    {
      text = " download artifacts",
      hl = HL.info,
      run = function(run)
        custom_input("  Download dir ", { default = "." }, function(dir)
          -- relative to where Neovim is, not to the run's repo, which gh runs in
          local target = vim.fn.fnamemodify((dir and dir ~= "") and dir or ".", ":p")
          run.repo.run({ "gh", "run", "download", run.id, "-D", target }, {
            notify = notify_opts,
            info_label = "Downloading artifacts for " .. run.label .. "...",
            success_label = "Artifacts downloaded to " .. target,
            failed_label = "Failed to download artifacts: ",
          })
        end)
      end,
    },
    {
      text = "󰜺 cancel",
      hl = HL.err,
      argv = run_cmd("cancel"),
      confirm = " 󰜺 Cancel run %s?",
      info = "Cancelling ",
      success = "Cancelled: ",
      failed = "Failed to cancel: ",
    },
    {
      text = " delete",
      hl = HL.err,
      argv = run_cmd("delete"),
      confirm = " 󰧧 DELETE run %s?",
      info = "Deleting ",
      success = "Deleted: ",
      failed = "Failed to delete: ",
    },
  },
})

local filter_items = require("config.features.git.filter_items")

local filter_form = pickers.field_filters(" Run filters ", {
  { key = "branch", label = "Branch", items = filter_items.branches, kind = "choice" },
  { key = "workflow", label = "Workflow", items = filter_items.workflows, kind = "choice" },
  { key = "user", label = "User", items = filter_items.users, kind = "text" },
}, function(filter, values)
  return vim.tbl_extend("force", filter, values)
end, require("config.cache").root)

local open_actions_picker = pickers.resource_list({
  name = "runs",
  notify = notify_opts,
  source = pickers.cached(run_data),
  filters = RUN_FILTERS,
  filter_form = filter_form,
  title = "  Actions",
  layout = { fullscreen = true, preview = true, preview_ratio = 0.4 },
  items = run_data.items,
  format = function(item, _)
    return run_data.row(item._run)
  end,
  on_confirm = function(item)
    local _, show = run_menu(item._run)

    show({ title = "  Action ", height = 0.55 })
  end,
})

M.gh_actions_picker = open_actions_picker

local workflows = repo_gh.resource({
  name = "gh.workflows",
  label = "workflows",
  ttl = CACHE_TTL_MS,
  fetch = function(callback, root)
    repo_gh.json({ "workflow", "list", "--json", "name,id,state" }, root, callback)
  end,
})

local function open_workflow_dispatch()
  local root = cache.root()

  workflows.load(function(data)
    if #data == 0 then
      vim.notify("No workflows found", vim.log.levels.WARN, notify_opts)
      return
    end

    local items = {}
    for _, wf in ipairs(data) do
      table.insert(items, {
        text = (wf.state == "active" and "  " or "  ") .. wf.name,
        _id = tostring(wf.id),
        _name = wf.name,
        _workflow = wf,
        hl = wf.state == "active" and HL.ok or HL.muted,
      })
    end

    pickers.menu_picker(items, function(item)
      -- ask the listed repo, which `gh` runs in: the current buffer may belong to another one
      local repo = record_actions.repo(item._workflow)

      repo.head(function(branch)
        if branch == "" then
          vim.notify("No branch checked out (detached HEAD)", vim.log.levels.WARN, notify_opts)
          return
        end

        repo.change("runs", { "gh", "workflow", "run", item._id, "--ref", branch }, {
          info_label = "Dispatching " .. item._name .. " on " .. branch .. "...",
          success_label = "Triggered " .. item._name .. " on " .. branch,
          failed_label = "Failed to dispatch workflow: ",
        })
      end)
    end, {
      title = "  Run workflow ",
      height = 0.4,
    })
  end, nil, nil, root)
end

M.gh_workflow_dispatch = open_workflow_dispatch

return M
