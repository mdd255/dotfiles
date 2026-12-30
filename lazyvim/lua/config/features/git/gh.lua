-- GitHub CLI operations: PR picker and PR actions. Create PR, reviewers and accounts live next door.
local input = require("config.utils.input")
local pickers = require("config.utils.picker")
local custom_input = input.custom_input
local editor_input = input.editor_input
local HL = input.HL
local prs = require("config.features.git.prs")
local repository = require("config.features.git.repo")
local pr_logic = require("config.features.git.pr")
local account = require("config.features.git.account")
local reviewers = require("config.features.git.reviewers")
local pr_create = require("config.features.git.pr_create")
local notify_opts = require("config.features.git.context").notify_opts

local M = {}

local PR_FILTERS = {
  { name = "All open", search = "" },
  { name = "My PRs", search = "author:@me" },
  { name = "Review requested", search = "user-review-requested:@me" },
  -- `gh pr list` only looks at open PRs unless told otherwise
  { name = "Closed", search = "is:closed is:unmerged", state = "all" },
}

local function mutate_pr(pr, cmd, words)
  pr.repo.change("remote", cmd, words)
end

local PR_ACTIONS = {
  {
    text = "󰿄 Checkout",
    hl = HL.ok,
    run = function(pr)
      pr.repo.change("local", { "gh", "pr", "checkout", pr.id }, {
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
      pr.repo.run({ "gh", "pr", "view", pr.id, "--web" }, {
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
      pr.repo.change("local", { "gh", "pr", "checkout", pr.id }, {
        quiet = true,
        failed_label = "Failed to checkout for diff: ",
        after = function()
          pr.repo.diff(pr.baseRefName .. "...HEAD")
        end,
      })
    end,
  },
  {
    text = " Merge",
    hl = HL.warn,
    run = function(pr)
      mutate_pr(pr, { "gh", "pr", "merge", pr.id, "--merge" }, {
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
      mutate_pr(pr, { "gh", "pr", "merge", pr.id, "--squash" }, {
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
      mutate_pr(pr, { "gh", "pr", "review", pr.id, "--approve" }, {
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
        mutate_pr(pr, { "gh", "pr", "comment", pr.id, "--body", body }, {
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
        mutate_pr(pr, { "gh", "pr", "edit", pr.id, "--title", title }, {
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
        mutate_pr(pr, { "gh", "pr", "edit", pr.id, "--body", body }, {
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
      pr.repo.pick_reviewers("󰭖 Edit reviewers · " .. ("#" .. pr.id), function(reviewers)
        if reviewers == "" then
          return
        end
        mutate_pr(pr, { "gh", "pr", "edit", pr.id, "--add-reviewer", reviewers }, {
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
      mutate_pr(pr, { "gh", "pr", "close", pr.id }, {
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
      mutate_pr(pr, { "gh", "pr", "ready", pr.id, "--undo" }, {
        success_label = "Converted to draft: " .. pr.label,
        failed_label = "Failed to convert to draft: ",
      })
    end,
  },
  {
    text = " Ready to review",
    hl = HL.ok,
    run = function(pr)
      mutate_pr(pr, { "gh", "pr", "ready", pr.id }, {
        success_label = "Marked ready for review: " .. pr.label,
        failed_label = "Failed to mark ready: ",
      })
    end,
  },
  {
    text = " View checks",
    hl = HL.info,
    run = function(pr)
      pr.repo.terminal({ "gh", "pr", "checks", pr.id, "--watch" })
    end,
  },
  {
    text = " Request changes",
    hl = HL.err,
    run = function(pr)
      editor_input("  Request changes — <C-CR> confirm ", {}, function(body)
        if body == "" then
          return
        end
        mutate_pr(pr, { "gh", "pr", "review", pr.id, "--request-changes", "--body", body }, {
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
        mutate_pr(pr, { "gh", "pr", "edit", pr.id, "--add-label", lbl }, {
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
      mutate_pr(pr, { "gh", "pr", "reopen", pr.id }, {
        success_label = "Reopened: " .. pr.label,
        failed_label = "Failed to reopen: ",
      })
    end,
  },
}

local function show_pr_actions(pr_item)
  local pr = pr_item._pr
  local repo = repository.at(pr.root)

  -- `gh pr view --json` has no review threads; only the GraphQL API does
  local query = "query($owner: String!, $name: String!, $number: Int!) {"
    .. " repository(owner: $owner, name: $name) { pullRequest(number: $number) {"
    .. " reviewThreads(first: 100) { nodes { isResolved isOutdated } } } } }"

  local cmd = {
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
  }

  repo.gh_query(cmd, { parse = pr_logic.unresolved_threads }, function(count)
    local title, title_hl = pr_logic.title(pr, count or 0)

    -- reuse the preview already rendered by format_pr_items
    local items = {}

    for _, a in ipairs(PR_ACTIONS) do
      table.insert(items, { text = a.text, hl = a.hl, run = a.run, preview = pr_item.preview })
    end

    local ctx = vim.tbl_extend(
      "force",
      pr,
      { repo = repo, id = tostring(pr.number), label = "#" .. pr.number .. " " .. pr.title }
    )

    pickers.action_menu(items, ctx, nil, {
      title = { { title, title_hl } },
      width = 0.8,
      height = 0.65,
      preview = "preview",
      show_preview = true,
    })
  end)
end

local open_gh_pr = pickers.resource_list({
  name = "PRs",
  notify = notify_opts,
  source = pickers.cached(prs),
  filters = PR_FILTERS,
  title = "  PRs",
  layout = { fullscreen = true, preview = true, preview_ratio = 0.5 },
  items = pr_logic.items,
  format = function(item, _)
    return pr_logic.row(item._pr)
  end,
  on_confirm = show_pr_actions,
})

M.gh_pr_picker = open_gh_pr

M.gh_switch_account = account.switch_account

function M.create_pr()
  pr_create.run(function()
    vim.schedule(open_gh_pr)
  end)
end

function M.warm_gh_cache()
  account.warm_cache()
  reviewers.collaborators.warm()
end

return M
