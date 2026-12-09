local utils = require("config.utils")
local exec_async = utils.exec_async
local term_cmd = utils.term_cmd
local custom_layout = utils.custom_layout
local make_refresh_action = utils.make_refresh_action
local HL = utils.HL
local custom_input = utils.custom_input
local snacks = require("snacks")
local M = {}

local cache = require("config.cache")
local CACHE_TTL_MS = 300000

local notify_opts = utils.notifier(" GH Actions")

local RUN_FILTERS = {
  { name = "Recent", status = nil },
  { name = "Running", status = "in_progress" },
  { name = "Failed", status = "failure" },
}

local run_filter_idx = 1

-- cache keys are scoped by cwd so switching repos never serves another repo's runs
local function run_cache_key(f)
  return "gh.runs." .. vim.fn.getcwd() .. "." .. (f.status or "recent")
end

local function workflows_cache_key()
  return "gh.workflows." .. vim.fn.getcwd()
end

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

local function make_runs_fetcher(filter)
  return function(callback)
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
    end)(callback)
  end
end

-- created on demand: keys depend on cwd at call time
local gh_runs_fetchers = {}

local function get_gh_runs(filter, callback)
  local key = run_cache_key(filter)

  if not cache.is_cached(key) then
    vim.notify("Loading runs...", vim.log.levels.INFO, notify_opts)
  end

  gh_runs_fetchers[key] = gh_runs_fetchers[key] or cache.wrap(key, CACHE_TTL_MS, make_runs_fetcher(filter))
  gh_runs_fetchers[key](callback)
end

-- only refetch the current repo's runs (fetchers run gh in the current cwd)
local function invalidate_runs()
  cache.invalidate_pattern("gh.runs." .. vim.fn.getcwd() .. ".")
end

local function notify_fetch_failed()
  -- failed fetches are negatively cached for 60s, so say so instead of silently returning
  vim.notify("No data (fetch failed, retry in up to 60s)", vim.log.levels.WARN, notify_opts)
end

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

local RUN_ACTIONS = {
  { text = "󰑓 re-run", key = "rerun", hl = HL.ok },
  { text = "󰑓 re-run failed jobs", key = "rerun_failed", hl = HL.warn },
  { text = " view log", key = "view_log", hl = HL.info },
  { text = " view log (failed)", key = "view_log_failed", hl = HL.info },
  { text = " watch live", key = "watch", hl = HL.info },
  { text = "󰹪 view jobs", key = "view_jobs", hl = HL.info },
  { text = "󰊯 open in browser", key = "browser", hl = HL.info },
  { text = " copy URL", key = "copy_url", hl = HL.info },
  { text = " download artifacts", key = "download", hl = HL.info },
  { text = "󰜺 cancel", key = "cancel", hl = HL.err },
  { text = " delete", key = "delete", hl = HL.err },
}

local function run_mutate_success()
  invalidate_runs()
end

local function run_action(action_key, run)
  if not run then
    return
  end

  local id = tostring(run.databaseId)
  local label = "#" .. id .. " (" .. (run.workflowName or "") .. ")"

  if action_key == "rerun" then
    exec_async({ "gh", "run", "rerun", id }, {
      notify = notify_opts,
      info_label = "Re-running " .. label .. "...",
      success_label = "Re-run triggered: " .. label,
      failed_label = "Failed to re-run: ",
      on_success = run_mutate_success,
    })
  elseif action_key == "rerun_failed" then
    exec_async({ "gh", "run", "rerun", "--failed", id }, {
      notify = notify_opts,
      info_label = "Re-running failed jobs for " .. label .. "...",
      success_label = "Re-run failed jobs triggered: " .. label,
      failed_label = "Failed to re-run failed jobs: ",
      on_success = run_mutate_success,
    })
  elseif action_key == "view_log" then
    term_cmd("gh run view " .. vim.fn.shellescape(id) .. " --log 2>&1 | less -R")
  elseif action_key == "view_log_failed" then
    term_cmd("gh run view " .. vim.fn.shellescape(id) .. " --log-failed 2>&1 | less -R")
  elseif action_key == "watch" then
    term_cmd("gh run watch " .. vim.fn.shellescape(id))
  elseif action_key == "view_jobs" then
    term_cmd("gh run view " .. vim.fn.shellescape(id) .. " 2>&1 | less")
  elseif action_key == "browser" then
    exec_async({ "gh", "run", "view", id, "--web" }, {
      notify = notify_opts,
      suppress_notify = true,
      failed_label = "Failed to open browser: ",
    })
  elseif action_key == "download" then
    custom_input("  Download dir ", { default = "." }, function(dir)
      local target = (dir and dir ~= "") and dir or "."
      exec_async({ "gh", "run", "download", id, "-D", target }, {
        notify = notify_opts,
        info_label = "Downloading artifacts for " .. label .. "...",
        success_label = "Artifacts downloaded to " .. target,
        failed_label = "Failed to download artifacts: ",
      })
    end)
  elseif action_key == "cancel" then
    confirm_dangerous(" 󰜺 Cancel run " .. label .. "?", function()
      exec_async({ "gh", "run", "cancel", id }, {
        notify = notify_opts,
        info_label = "Cancelling " .. label .. "...",
        success_label = "Cancelled: " .. label,
        failed_label = "Failed to cancel: ",
        on_success = run_mutate_success,
      })
    end)
  elseif action_key == "delete" then
    confirm_dangerous(" 󰧧 DELETE run " .. label .. "?", function()
      exec_async({ "gh", "run", "delete", id }, {
        notify = notify_opts,
        info_label = "Deleting " .. label .. "...",
        success_label = "Deleted: " .. label,
        failed_label = "Failed to delete: ",
        on_success = run_mutate_success,
      })
    end)
  elseif action_key == "copy_url" then
    if run.url and run.url ~= vim.NIL and run.url ~= "" then
      vim.fn.setreg("+", run.url)
      vim.notify("Copied: " .. run.url, vim.log.levels.INFO, notify_opts)
    else
      vim.notify("No URL for this run", vim.log.levels.WARN, notify_opts)
    end
  end
end

local function open_actions_picker()
  local f = RUN_FILTERS[run_filter_idx]
  local items = {}

  local function populate_items(runs)
    items = {}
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
  end

  get_gh_runs(f, function(runs)
    if not runs then
      notify_fetch_failed()
      return
    end

    populate_items(runs)

    snacks.picker.pick({
      finder = function()
        return items
      end,
      format = function(item, _)
        local run = item._run
        local conclusion = run.conclusion
        local hl = (conclusion and conclusion ~= "" and conclusion ~= vim.NIL)
            and (CONCLUSION_HLS[conclusion] or HL.text)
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
      preview = "preview",
      layout = custom_layout({
        title = { { "  Actions · " .. f.name, "DiagnosticInfo" } },
        fullscreen = true,
        preview = true,
        preview_ratio = 0.4,
      }),
      actions = {
        cycle_filter = function(picker)
          run_filter_idx = run_filter_idx % #RUN_FILTERS + 1
          picker:close()
          vim.schedule(open_actions_picker)
        end,
        refresh = make_refresh_action(invalidate_runs, function(cb)
          get_gh_runs(f, cb)
        end, populate_items),
      },
      win = {
        input = {
          keys = {
            ["<C-o>"] = {
              "cycle_filter",
              mode = { "i", "n" },
              desc = "Cycle filter (Recent → Running → Failed)",
            },
            ["<C-k>"] = { "refresh", mode = { "i", "n" }, desc = "Refresh runs" },
          },
        },
      },
      confirm = function(picker, item)
        picker:close()
        if not item then
          return
        end
        vim.schedule(function()
          utils.action_menu(RUN_ACTIONS, item._run, run_action, {
            title = "  Action ",
            height = 0.55,
          })
        end)
      end,
    })
  end)
end

function M.gh_actions_picker()
  run_filter_idx = 1
  require("config.git-functions.utils").ensure_gh_account(open_actions_picker)
end

local workflow_fetchers = {}

local function get_workflows(callback)
  local key = workflows_cache_key()

  workflow_fetchers[key] = workflow_fetchers[key]
    or cache.wrap(
      key,
      CACHE_TTL_MS,
      utils.system_async({ "gh", "workflow", "list", "--json", "name,id,state" }, notify_opts, "Failed to list workflows", function(out)
        local data = utils.safe_json_decode(out, "Failed to parse workflow list", notify_opts)
        return (data and #data > 0) and data or nil
      end)
    )

  workflow_fetchers[key](callback)
end

function M.gh_workflow_dispatch()
  if not cache.is_cached(workflows_cache_key()) then
    vim.notify("Loading workflows...", vim.log.levels.INFO, notify_opts)
  end

  get_workflows(function(data)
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
      local branch = vim.b.gitsigns_head or vim.trim(vim.fn.system("git branch --show-current"))

      exec_async({ "gh", "workflow", "run", item._id, "--ref", branch }, {
        notify = notify_opts,
        info_label = "Dispatching " .. item._name .. " on " .. branch .. "...",
        success_label = "Triggered " .. item._name .. " on " .. branch,
        failed_label = "Failed to dispatch workflow: ",
        on_success = invalidate_runs,
      })
    end, {
      title = "  Run workflow ",
      height = 0.4,
    })
  end)
end

return M
