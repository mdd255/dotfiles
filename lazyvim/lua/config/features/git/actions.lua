local utils = require("config.utils")
local exec_async = utils.exec_async
local term_cmd = utils.term_cmd
local HL = utils.HL
local custom_input = utils.custom_input
local M = {}

local cache = require("config.cache")
local CACHE_TTL_MS = 300000

local notify_opts = { title = " GH Actions" }

local RUN_FILTERS = {
  { name = "Recent", status = nil },
  { name = "Running", status = "in_progress" },
  { name = "Failed", status = "failure" },
}

local CONCLUSION_HLS = {
  success = HL.ok,
  failure = HL.err,
  cancelled = HL.warn,
  skipped = HL.muted,
  timed_out = HL.err,
  action_required = HL.warn,
  startup_failure = HL.err,
  neutral = HL.muted,
  stale = HL.muted,
}

local function safe_str(v)
  if v == nil or v == vim.NIL then
    return "N/A"
  end

  return tostring(v)
end

local function fetch_runs(callback, root, filter)
  local cmd = {
    "gh",
    "run",
    "list",
    "--limit",
    "30",
    "--json",
    "databaseId,displayTitle,headBranch,status,conclusion,workflowName,event,createdAt,updatedAt,number,headSha,startedAt,url",
  }

  if filter.status then
    vim.list_extend(cmd, { "--status", filter.status })
  end

  utils.system_async(cmd, notify_opts, "Failed to list runs", function(out)
    return utils.safe_json_decode(out, "Failed to parse run list", notify_opts)
  end, { cwd = root })(callback)
end

local runs = cache.resource({
  name = "gh.runs",
  ttl = CACHE_TTL_MS,
  repo = true,
  account = true,
  key = function(filter)
    return filter.status or "recent"
  end,
  fetch = fetch_runs,
})

local function run_preview(run)
  local conclusion = run.conclusion
  local status_str = run.status or ""

  if conclusion and conclusion ~= "" and conclusion ~= vim.NIL then
    status_str = status_str .. " / " .. conclusion
  end

  return table.concat({
    "number:   " .. tostring(run.number),
    "id:       " .. tostring(run.databaseId),
    "title:    " .. (run.displayTitle or "N/A"),
    "workflow: " .. (run.workflowName or "N/A"),
    "branch:   " .. safe_str(run.headBranch),
    "event:    " .. (run.event or "N/A"),
    "status:   " .. status_str,
    "sha:      " .. ((run.headSha and run.headSha ~= vim.NIL) and run.headSha:sub(1, 10) or "N/A"),
    "created:  " .. safe_str(run.createdAt),
    "updated:  " .. safe_str(run.updatedAt),
  }, "\n")
end

local confirm_dangerous = utils.confirm_dangerous

local mutate_run = utils.mutator(notify_opts, runs.drop)

local RUN_ACTIONS = {
  {
    text = "󰑓 re-run",
    hl = HL.ok,
    run = function(run)
      mutate_run({ "gh", "run", "rerun", run.id }, {
        info_label = "Re-running " .. run.label .. "...",
        success_label = "Re-run triggered: " .. run.label,
        failed_label = "Failed to re-run: ",
      })
    end,
  },
  {
    text = "󰑓 re-run failed jobs",
    hl = HL.warn,
    run = function(run)
      mutate_run({ "gh", "run", "rerun", "--failed", run.id }, {
        info_label = "Re-running failed jobs for " .. run.label .. "...",
        success_label = "Re-run failed jobs triggered: " .. run.label,
        failed_label = "Failed to re-run failed jobs: ",
      })
    end,
  },
  {
    text = " view log",
    hl = HL.info,
    run = function(run)
      term_cmd("gh run view " .. vim.fn.shellescape(run.id) .. " --log 2>&1 | less -R")
    end,
  },
  {
    text = " view log (failed)",
    hl = HL.info,
    run = function(run)
      term_cmd("gh run view " .. vim.fn.shellescape(run.id) .. " --log-failed 2>&1 | less -R")
    end,
  },
  {
    text = " watch live",
    hl = HL.info,
    run = function(run)
      term_cmd("gh run watch " .. vim.fn.shellescape(run.id))
    end,
  },
  {
    text = "󰹪 view jobs",
    hl = HL.info,
    run = function(run)
      term_cmd("gh run view " .. vim.fn.shellescape(run.id) .. " 2>&1 | less")
    end,
  },
  {
    text = "󰊯 open in browser",
    hl = HL.info,
    run = function(run)
      exec_async({ "gh", "run", "view", run.id, "--web" }, {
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
      if run.url and run.url ~= vim.NIL and run.url ~= "" then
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
        local target = (dir and dir ~= "") and dir or "."
        exec_async({ "gh", "run", "download", run.id, "-D", target }, {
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
    run = function(run)
      confirm_dangerous(" 󰜺 Cancel run " .. run.label .. "?", function()
        mutate_run({ "gh", "run", "cancel", run.id }, {
          info_label = "Cancelling " .. run.label .. "...",
          success_label = "Cancelled: " .. run.label,
          failed_label = "Failed to cancel: ",
        })
      end)
    end,
  },
  {
    text = " delete",
    hl = HL.err,
    run = function(run)
      confirm_dangerous(" 󰧧 DELETE run " .. run.label .. "?", function()
        mutate_run({ "gh", "run", "delete", run.id }, {
          info_label = "Deleting " .. run.label .. "...",
          success_label = "Deleted: " .. run.label,
          failed_label = "Failed to delete: ",
        })
      end)
    end,
  },
}

local open_actions_picker = utils.cached_picker({
  name = "runs",
  notify = notify_opts,
  resource = runs,
  filters = RUN_FILTERS,
  title = "  Actions",
  layout = { fullscreen = true, preview = true, preview_ratio = 0.4 },
  items = function(runs)
    local items = {}

    for _, run in ipairs(runs) do
      table.insert(items, {
        text = string.format(
          "%-28s   %-18s %s",
          safe_str(run.displayTitle):sub(1, 26),
          safe_str(run.headBranch):sub(1, 15),
          safe_str(run.startedAt)
        ),
        _run = run,
        preview = { text = run_preview(run), ft = "text" },
      })
    end

    return items
  end,
  format = function(item, _)
    local run = item._run
    local conclusion = run.conclusion
    local hl = (conclusion and conclusion ~= "" and conclusion ~= vim.NIL) and (CONCLUSION_HLS[conclusion] or HL.text)
      or HL.info
    local title_col = string.format("%-70s", safe_str(run.displayTitle):sub(1, 65))
    local branch_col = string.format("%-27s", safe_str(run.headBranch):sub(1, 25))
    local date_col = run.startedAt or ""
    return {
      { title_col, hl },
      { branch_col, "Function" },
      { date_col, "Comment" },
    }
  end,
  on_confirm = function(item)
    local run = item._run
    local id = tostring(run.databaseId)
    local ctx = vim.tbl_extend("force", run, { id = id, label = "#" .. id .. " (" .. (run.workflowName or "") .. ")" })

    utils.action_menu(RUN_ACTIONS, ctx, nil, {
      title = "  Action ",
      height = 0.55,
    })
  end,
})

function M.gh_actions_picker()
  require("config.features.git.account").ensure_gh_account(open_actions_picker)
end

local workflows = cache.resource({
  name = "gh.workflows",
  ttl = CACHE_TTL_MS,
  repo = true,
  account = true,
  fetch = function(callback, root)
    utils.system_async(
      { "gh", "workflow", "list", "--json", "name,id,state" },
      notify_opts,
      "Failed to list workflows",
      function(out)
        local data = utils.safe_json_decode(out, "Failed to parse workflow list", notify_opts)
        return (data and #data > 0) and data or nil
      end,
      { cwd = root }
    )(callback)
  end,
})

function M.gh_workflow_dispatch()
  if not workflows.is_cached() then
    vim.notify("Loading workflows...", vim.log.levels.INFO, notify_opts)
  end

  workflows.get(function(data)
    if not data then
      vim.notify("No workflows found", vim.log.levels.WARN, notify_opts)
      return
    end

    local items = {}
    for _, wf in ipairs(data) do
      table.insert(items, {
        text = (wf.state == "active" and "  " or "  ") .. wf.name,
        _id = tostring(wf.id),
        _name = wf.name,
        hl = wf.state == "active" and HL.ok or HL.muted,
      })
    end

    utils.menu_picker(items, function(item)
      -- ask the cwd repo, which `gh` runs in: the current buffer may belong to another one
      local branch = vim.trim(vim.fn.system("git branch --show-current"))

      if branch == "" then
        vim.notify("No branch checked out (detached HEAD)", vim.log.levels.WARN, notify_opts)
        return
      end

      exec_async({ "gh", "workflow", "run", item._id, "--ref", branch }, {
        notify = notify_opts,
        info_label = "Dispatching " .. item._name .. " on " .. branch .. "...",
        success_label = "Triggered " .. item._name .. " on " .. branch,
        failed_label = "Failed to dispatch workflow: ",
        on_success = runs.drop,
      })
    end, {
      title = "  Run workflow ",
      height = 0.4,
    })
  end)
end

return M
