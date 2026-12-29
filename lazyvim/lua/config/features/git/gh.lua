-- GitHub CLI operations: PR picker and PR actions. Create PR, reviewers and accounts live next door.
local utils = require("config.utils")
local mutation = require("config.utils.mutation")
local exec_async = utils.exec_async
local custom_input = utils.custom_input
local editor_input = utils.editor_input
local HL = utils.HL
local cache = require("config.cache")
local pr_logic = require("config.features.git.pr")
local shared = require("config.features.git.utils")
local account = require("config.features.git.account")
local reviewers = require("config.features.git.reviewers")
local pr_create = require("config.features.git.pr_create")
local notify_opts = shared.notify_opts
local invalidate_current_branch = shared.invalidate_current_branch

local M = {}

local PR_FILTERS = {
  { name = "All open", search = "" },
  { name = "My PRs", search = "author:@me" },
  { name = "Review requested", search = "user-review-requested:@me" },
  -- `gh pr list` only looks at open PRs unless told otherwise
  { name = "Closed", search = "is:closed is:unmerged", state = "all" },
}

local PR_TTL_MS = 5 * 60 * 1000 -- 5m

local function fetch_prs(callback, root, filter)
  local cmd = {
    "gh",
    "pr",
    "list",
    "--limit",
    "50",
    "--json",
    "number,title,author,headRefName,baseRefName,isDraft,createdAt,updatedAt,reviewDecision,labels,url,body,additions,deletions,changedFiles,mergeable,mergeStateStatus,reviews,reviewRequests,comments",
  }

  if filter.search and filter.search ~= "" then
    vim.list_extend(cmd, { "--search", filter.search })
  end

  if filter.state then
    vim.list_extend(cmd, { "--state", filter.state })
  end

  utils.system_async(cmd, notify_opts, "Failed to list PRs", function(out)
    return utils.safe_json_decode(out, "Failed to parse PR list", notify_opts)
  end, { cwd = root })(callback)
end

local prs = cache.resource({
  name = "gh.prs",
  ttl = PR_TTL_MS,
  repo = true,
  account = true,
  key = function(filter)
    return filter.search
  end,
  fetch = fetch_prs,
})

local PR_STATE_HLS = {
  CLEAN = HL.ok,
  DIRTY = HL.err,
  BLOCKED = HL.err,
  BEHIND = HL.warn,
  UNSTABLE = HL.warn,
}

local PR_REVIEW_HLS = {
  APPROVED = HL.ok,
  CHANGES_REQUESTED = HL.err,
  REVIEW_REQUIRED = HL.warn,
}

local mutate_pr = mutation.mutator(notify_opts, prs.drop)

local PR_ACTIONS = {
  {
    text = "󰿄 Checkout",
    hl = HL.ok,
    run = function(pr)
      mutation.mutator(notify_opts, invalidate_current_branch)({ "gh", "pr", "checkout", pr.id }, {
        info_label = "Checking out " .. pr.label .. "...",
        success_label = "Checked out: " .. pr.label,
        failed_label = "Failed to checkout: ",
      })
    end,
  },
  {
    text = "󰊯 Open browser",
    hl = HL.info,
    run = function(pr)
      exec_async({ "gh", "pr", "view", pr.id, "--web" }, {
        notify = notify_opts,
        suppress_notify = true,
        failed_label = "Failed to open browser: ",
      })
    end,
  },
  {
    text = " Copy URL",
    hl = HL.info,
    run = function(pr)
      vim.fn.setreg("+", pr.url)
      vim.notify("Copied: " .. pr.url, vim.log.levels.INFO, notify_opts)
    end,
  },
  {
    text = " View diff",
    hl = HL.info,
    run = function(pr)
      exec_async({ "gh", "pr", "checkout", pr.id }, {
        notify = notify_opts,
        suppress_notify = true,
        failed_label = "Failed to checkout for diff: ",
        on_success = function()
          invalidate_current_branch()
          vim.cmd("DiffviewOpen " .. pr.baseRefName .. "...HEAD")
        end,
      })
    end,
  },
  {
    text = " Merge",
    hl = HL.warn,
    run = function(pr)
      mutate_pr({ "gh", "pr", "merge", pr.id, "--merge" }, {
        info_label = "Merging " .. pr.label .. "...",
        success_label = "Merged: " .. pr.label,
        failed_label = "Failed to merge: ",
      })
    end,
  },
  {
    text = " Merge squash",
    hl = HL.warn,
    run = function(pr)
      mutate_pr({ "gh", "pr", "merge", pr.id, "--squash" }, {
        info_label = "Squash merging " .. pr.label .. "...",
        success_label = "Squash merged: " .. pr.label,
        failed_label = "Failed to squash merge: ",
      })
    end,
  },
  {
    text = " Approve",
    hl = HL.ok,
    run = function(pr)
      mutate_pr({ "gh", "pr", "review", pr.id, "--approve" }, {
        success_label = "Approved: " .. pr.label,
        failed_label = "Failed to approve: ",
      })
    end,
  },
  {
    text = " Comment",
    hl = HL.ident,
    run = function(pr)
      editor_input("  PR Body — <C-CR> confirm ", {}, function(body)
        if body == "" then
          return
        end
        mutate_pr({ "gh", "pr", "comment", pr.id, "--body", body }, {
          success_label = "Comment added to: " .. pr.label,
          failed_label = "Failed to add comment: ",
        })
      end)
    end,
  },
  {
    text = " Edit title",
    hl = HL.ident,
    run = function(pr)
      custom_input("  Edit title ", { default = pr.title }, function(title)
        if not title or title == "" then
          return
        end
        mutate_pr({ "gh", "pr", "edit", pr.id, "--title", title }, {
          success_label = "Title updated: " .. pr.label,
          failed_label = "Failed to update title: ",
        })
      end)
    end,
  },
  {
    text = " Edit body",
    hl = HL.ident,
    run = function(pr)
      local default_lines = vim.split(pr.body or "", "\n", { plain = true })
      editor_input("  PR Body — <C-CR> confirm ", default_lines, function(body)
        mutate_pr({ "gh", "pr", "edit", pr.id, "--body", body }, {
          success_label = "Body updated: " .. pr.label,
          failed_label = "Failed to update body: ",
        })
      end)
    end,
  },
  {
    text = " Edit reviewers",
    hl = HL.ident,
    run = function(pr)
      reviewers.select("󰭖 Edit reviewers · " .. ("#" .. pr.id), function(reviewers)
        if reviewers == "" then
          return
        end
        mutate_pr({ "gh", "pr", "edit", pr.id, "--add-reviewer", reviewers }, {
          success_label = "Reviewers updated: " .. pr.label,
          failed_label = "Failed to update reviewers: ",
        })
      end)
    end,
  },
  {
    text = " Close PR",
    hl = HL.err,
    run = function(pr)
      mutate_pr({ "gh", "pr", "close", pr.id }, {
        info_label = "Closing " .. pr.label .. "...",
        success_label = "Closed: " .. pr.label,
        failed_label = "Failed to close: ",
      })
    end,
  },
  {
    text = " Convert to draft",
    hl = HL.muted,
    run = function(pr)
      mutate_pr({ "gh", "pr", "ready", pr.id, "--undo" }, {
        success_label = "Converted to draft: " .. pr.label,
        failed_label = "Failed to convert to draft: ",
      })
    end,
  },
  {
    text = " Ready to review",
    hl = HL.ok,
    run = function(pr)
      mutate_pr({ "gh", "pr", "ready", pr.id }, {
        success_label = "Marked ready for review: " .. pr.label,
        failed_label = "Failed to mark ready: ",
      })
    end,
  },
  {
    text = " View checks",
    hl = HL.info,
    run = function(pr)
      utils.term_cmd("gh pr checks " .. pr.id .. " --watch")
    end,
  },
  {
    text = " Request changes",
    hl = HL.err,
    run = function(pr)
      editor_input("  PR Body — <C-CR> confirm ", {}, function(body)
        if body == "" then
          return
        end
        mutate_pr({ "gh", "pr", "review", pr.id, "--request-changes", "--body", body }, {
          success_label = "Requested changes: " .. pr.label,
          failed_label = "Failed to request changes: ",
        })
      end)
    end,
  },
  {
    text = " Add label",
    hl = HL.ident,
    run = function(pr)
      custom_input("  Labels ", {}, function(lbl)
        if not lbl or lbl == "" then
          return
        end
        mutate_pr({ "gh", "pr", "edit", pr.id, "--add-label", lbl }, {
          success_label = "Label(s) added: " .. pr.label,
          failed_label = "Failed to add label: ",
        })
      end)
    end,
  },
  {
    text = "󰑓 Reopen",
    hl = HL.ok,
    run = function(pr)
      mutate_pr({ "gh", "pr", "reopen", pr.id }, {
        success_label = "Reopened: " .. pr.label,
        failed_label = "Failed to reopen: ",
      })
    end,
  },
}

local function show_pr_actions(pr_item)
  local pr = pr_item._pr

  -- `gh pr view --json` has no review threads; only the GraphQL API does
  local query = "query($owner: String!, $name: String!, $number: Int!) {"
    .. " repository(owner: $owner, name: $name) { pullRequest(number: $number) {"
    .. " reviewThreads(first: 100) { nodes { isResolved isOutdated } } } } }"

  utils.run({
    "gh",
    "api",
    "graphql",
    "-f",
    "query=" .. query,
    "-F",
    "owner={owner}",
    "-F",
    "name={repo}",
    "-F",
    "number=" .. pr.number,
  }, {}, function(result)
    local unresolved = 0

    if result.code == 0 then
      unresolved = pr_logic.unresolved_threads(result.stdout)
    end

    local merge_icon = pr_logic.MERGE_STATE_ICONS[pr.mergeStateStatus or ""] or "?"
    local unresolved_str = unresolved > 0 and (" · " .. unresolved .. " unresolved 󰅺") or ""
    local title = string.format(" #%d · %s %s%s", pr.number, merge_icon, pr.mergeStateStatus or "?", unresolved_str)
    local title_hl = PR_STATE_HLS[pr.mergeStateStatus or ""] or HL.info

    if pr.isDraft then
      title_hl = HL.muted
    end

    -- reuse the preview already rendered by format_pr_items
    local items = {}

    for _, a in ipairs(PR_ACTIONS) do
      table.insert(items, { text = a.text, hl = a.hl, run = a.run, preview = pr_item.preview })
    end

    local ctx = vim.tbl_extend("force", pr, { id = tostring(pr.number), label = "#" .. pr.number .. " " .. pr.title })

    utils.action_menu(items, ctx, nil, {
      title = { { title, title_hl } },
      width = 0.8,
      height = 0.65,
      preview = "preview",
      show_preview = true,
    })
  end)
end

local open_gh_pr = utils.cached_picker({
  name = "PRs",
  notify = notify_opts,
  resource = prs,
  filters = PR_FILTERS,
  title = "  PRs",
  layout = { fullscreen = true, preview = true, preview_ratio = 0.5 },
  items = pr_logic.items,
  format = function(item, _)
    local pr = item._pr

    local status_hl = PR_STATE_HLS[pr.mergeStateStatus or ""] or HL.muted

    if pr.isDraft then
      status_hl = HL.muted
    end

    local review_hl = PR_REVIEW_HLS[pr.reviewDecision or ""] or HL.muted

    local draft_icon = pr.isDraft and " " or " "
    local review_icon = pr_logic.REVIEW_DECISION_ICONS[pr.reviewDecision] or " "
    local merge_icon = pr_logic.MERGE_STATE_ICONS[pr.mergeStateStatus] or "?"

    return {
      { draft_icon .. " ", status_hl },
      { merge_icon .. " ", status_hl },
      { string.format("%-5d ", pr.number), "DiagnosticInfo" },
      { string.format("%-55s  ", pr.title:sub(1, 55)), "Normal" },
      { review_icon .. " ", review_hl },
      { " " .. pr.author.login:sub(1, 25), "Function" },
    }
  end,
  on_confirm = show_pr_actions,
})

function M.gh_pr_picker()
  account.ensure_gh_account(open_gh_pr)
end

M.gh_switch_account = account.switch_account

function M.create_pr()
  account.ensure_gh_account(function()
    pr_create.run(function()
      prs.drop()
      vim.schedule(open_gh_pr)
    end)
  end)
end

function M.warm_gh_cache()
  account.warm_cache()
  reviewers.collaborators.get(function() end)
end

return M
