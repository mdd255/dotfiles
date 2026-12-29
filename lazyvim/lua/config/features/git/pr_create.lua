-- Create PR: the form, the push of the head branch and `gh pr create`.
local exec = require("config.utils.exec")
local forms = require("config.utils.form")
local exec_async = exec.exec_async
local snacks = require("snacks")
local shared = require("config.features.git.utils")
local collaborators = require("config.features.git.reviewers").collaborators
local notify_opts = shared.notify_opts
local context = require("config.features.git.context")
local get_branches = shared.get_branches

local M = {}

local pr_logic = require("config.features.git.pr")
local prs = require("config.features.git.prs")
local CREATING_NOTIF_ID = "gh_pr_creating"

local function branch_items(skip_key)
  return function(cb, data)
    get_branches(false, true)(function(branches)
      cb(vim.tbl_filter(function(b)
        return b ~= data[skip_key]
      end, branches or {}))
    end)
  end
end

local function prompt_pr_form(defaults, callback)
  forms.form({
    title = "   Create Pull Request ",
    submit_label = "create",
    notify_title = notify_opts.title,
    start_row = 2, -- cursor starts on Base
    fields = {
      {
        key = "target",
        icon = "",
        label = "Target",
        value = defaults.target,
        hint = "branch to open the PR from",
        required = true,
        items = branch_items(),
      },
      {
        key = "base",
        icon = "",
        label = "Base",
        value = defaults.base,
        hint = "<Tab> to choose branch to merge into",
        required = true,
        items = branch_items("target"),
      },
      {
        key = "title",
        icon = "",
        label = "Title",
        value = defaults.title,
        hint = "pull request title",
        required = true,
      },
      {
        key = "reviewers",
        icon = "󰭖",
        label = "Reviewers",
        hint = "<Tab> to choose reviewers",
        compact = true,
        items = function(cb)
          collaborators.get(function(collabs)
            cb(vim.tbl_map(function(c)
              return c.text
            end, collabs or {}))
          end)
        end,
      },
      { key = "label", icon = "", label = "Label", hint = "optional" },
    },
    body = { hint = "Describe your changes (markdown)…" },
    on_submit = callback,
  })
end

function M.run(on_created)
  local function create_pr_with_gh(data)
    local args = pr_logic.create_args(data)

    local cmd_str = table.concat(args, " ")

    local function hide_creating()
      snacks.notifier.hide(CREATING_NOTIF_ID)
    end

    local function create_pr()
      exec_async(args, {
        notify = notify_opts,
        success_label = "PR created successfully: ",
        failed_label = "Failed to create PR: ",
        on_success = function()
          hide_creating()
          vim.cmd("stopinsert")
          on_created()
        end,
        on_failure = function()
          hide_creating()
          vim.notify("Command:\n" .. cmd_str, vim.log.levels.WARN, notify_opts)
        end,
      })
    end

    -- skip the push when origin already has the head branch at the same commit
    exec.run({ "git", "rev-parse", data.target }, { text = true }, function(local_res)
      local local_sha = local_res.code == 0 and vim.trim(local_res.stdout or "") or ""

      exec.run({ "git", "ls-remote", "--heads", "origin", data.target }, { text = true }, function(remote_res)
        local remote = remote_res.code == 0 and vim.trim(remote_res.stdout or "") or ""

        if not pr_logic.needs_push(local_sha, remote) then
          create_pr()
          return
        end

        exec_async({ "git", "push", "-v", "-u", "origin", data.target }, {
          notify = notify_opts,
          suppress_notify = true,
          failed_label = "Failed to push branch: ",
          on_success = function()
            prs.drop() -- stale even if creating the PR then fails
            create_pr()
          end,
          on_failure = hide_creating,
        })
      end)
    end)
  end

  local function git_out(args, cb)
    exec.run(args, { text = true }, function(res)
      cb(res.code == 0 and vim.trim(res.stdout or "") or "")
    end)
  end

  git_out({ "git", "log", "-1", "--pretty=%s" }, function(title)
    git_out({ "git", "symbolic-ref", "--short", "refs/remotes/origin/HEAD" }, function(ref)
      context.branch(function(head)
        local base = pr_logic.default_base(ref, head)

        prompt_pr_form({ target = head, base = base, title = title }, function(d)
          vim.notify(
            "PR Creating...",
            vim.log.levels.INFO,
            vim.tbl_extend("force", notify_opts, { id = CREATING_NOTIF_ID, timeout = false })
          )
          d.assignee = "@me"
          create_pr_with_gh(d)
        end)
      end)
    end)
  end)
end

return M
