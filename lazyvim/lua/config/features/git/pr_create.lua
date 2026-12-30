-- Create PR: the form, the push of the head branch and `gh pr create`.
local forms = require("config.utils.form")
local repository = require("config.features.git.repo")
local snacks = require("snacks")
local notify_opts = require("config.features.git.context").notify_opts

local M = {}

local CREATING_NOTIF_ID = "gh_pr_creating"

local function branch_items(repo, skip_key)
  return function(cb, data)
    repo.branches(function(names)
      cb(names and vim.tbl_filter(function(b)
        return b ~= data[skip_key]
      end, names))
    end)
  end
end

local function prompt_pr_form(repo, defaults, callback)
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
        items = branch_items(repo),
      },
      {
        key = "base",
        icon = "",
        label = "Base",
        value = defaults.base,
        hint = "<Tab> to choose branch to merge into",
        required = true,
        depends = { "target" },
        items = branch_items(repo, "target"),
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
        kind = "list",
        items = repo.collaborators,
      },
      { key = "label", icon = "", label = "Label", hint = "optional" },
    },
    body = { hint = "Describe your changes (markdown)…" },
    on_submit = callback,
  })
end

local function git_out(repo, args, cb)
  repo.query(args, function(out)
    cb(out or "")
  end)
end

--- Base branch offered for a new PR, from origin's default ref ("" when unknown).
--- Empty when that is the head itself: a PR cannot go into its own branch.
local function default_base(origin_ref, head)
  local base = origin_ref:gsub("^origin/", "")

  if base == "" then
    base = "main"
  end

  return base == head and "" or base
end

local function gather_defaults(repo, cb)
  git_out(repo, { "git", "log", "-1", "--pretty=%s" }, function(title)
    git_out(repo, { "git", "symbolic-ref", "--short", "refs/remotes/origin/HEAD" }, function(ref)
      repo.head(function(head)
        cb({ target = head, base = default_base(ref, head), title = title })
      end)
    end)
  end)
end

--- False when origin already has the head branch at the same commit, or is the only one to have it.
---@param local_sha string "" when there is no local branch
---@param ls_remote string output of `git ls-remote --heads`
local function needs_push(local_sha, ls_remote)
  local remote_sha = ls_remote:match("^(%x+)")

  if local_sha == "" then
    return remote_sha == nil
  end

  return local_sha ~= remote_sha
end

--- Whether origin's commit already contains the local head, which a push would then be refused for.
local function behind_origin(repo, head, remote_sha, cb)
  -- origin's commit may not be here yet
  repo.query({ "git", "fetch", "origin", "refs/heads/" .. head }, function()
    repo.query({ "git", "merge-base", "--is-ancestor", head, remote_sha }, function(out)
      cb(out ~= nil)
    end)
  end)
end

local function push_if_needed(repo, head, on_pushed, on_failure)
  git_out(repo, { "git", "rev-parse", head }, function(local_sha)
    git_out(repo, { "git", "ls-remote", "--heads", "origin", "refs/heads/" .. head }, function(remote)
      if not needs_push(local_sha, remote) then
        on_pushed()
        return
      end

      local function push()
        -- "remote": the lists are stale even if creating the PR then fails
        repo.change("remote", { "git", "push", "-v", "-u", "origin", head }, {
          quiet = true,
          failed_label = "Failed to push branch: ",
          after = on_pushed,
          on_failure = on_failure,
        })
      end

      local remote_sha = remote:match("^(%x+)")

      if local_sha == "" or not remote_sha then
        push()
        return
      end

      behind_origin(repo, head, remote_sha, function(behind)
        if behind then
          on_pushed()
        else
          push()
        end
      end)
    end)
  end)
end

--- Argv of `gh pr create` for the submitted form.
local function create_args(data)
  local args = { "gh", "pr", "create", "--base", data.base, "--head", data.target, "--title", data.title }
  vim.list_extend(args, { "--body", data.body })

  for _, key in ipairs({ "assignee", "reviewers", "label" }) do
    if data[key] ~= "" then
      vim.list_extend(args, { key == "reviewers" and "--reviewer" or "--" .. key, data[key] })
    end
  end

  return args
end

local function hide_creating()
  snacks.notifier.hide(CREATING_NOTIF_ID)
end

local function create_pr(repo, data, on_created)
  local args = create_args(data)

  repo.change("remote", args, {
    success_label = "PR created successfully: ",
    failed_label = "Failed to create PR: ",
    after = function()
      hide_creating()
      vim.cmd("stopinsert")
      on_created()
    end,
    on_failure = function()
      hide_creating()
      vim.notify("Command:\n" .. table.concat(args, " "), vim.log.levels.WARN, notify_opts)
    end,
  })
end

local function submit(repo, data, on_created)
  vim.notify(
    "PR Creating...",
    vim.log.levels.INFO,
    vim.tbl_extend("force", notify_opts, { id = CREATING_NOTIF_ID, timeout = false })
  )
  data.assignee = "@me"

  repo.ensure(function()
    push_if_needed(repo, data.target, function()
      create_pr(repo, data, on_created)
    end, hide_creating)
  end, hide_creating)
end

function M.run(on_created)
  -- the PR goes into the repo the form was opened in, wherever Neovim is by then
  local repo = repository.open()

  -- switch now, so its notice comes before the form and not while the PR is being created
  repo.use_account(function()
    gather_defaults(repo, function(defaults)
      prompt_pr_form(repo, defaults, function(data)
        submit(repo, data, on_created)
      end)
    end)
  end)
end

return M
