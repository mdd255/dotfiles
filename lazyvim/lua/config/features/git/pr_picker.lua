-- The PR picker and what can be done with a PR. Create PR, reviewers and accounts live next door.
local input = require("config.utils.input")
local pickers = require("config.utils.picker")
local HL = input.HL
local pr_data = require("config.features.git.pr_data")
local account = require("config.features.git.account")
local reviewers = require("config.features.git.reviewers")
local pr_create = require("config.features.git.pr_create")
local record_actions = require("config.features.git.record_actions")
local notify_opts = require("config.features.git.context").notify_opts

local M = {}

local PR_FILTERS = {
  { name = "All open", search = "" },
  { name = "My PRs", search = "author:@me" },
  { name = "Review requested", search = "user-review-requested:@me" },
  -- `gh pr list` only looks at open PRs unless told otherwise
  { name = "Closed", search = "is:closed is:unmerged", state = "all" },
}

--- `gh pr <verb> <number> [flags] [answer]`
local function pr_cmd(verb, ...)
  local flags = { ... }

  return function(pr, answer)
    local argv = { "gh", "pr", verb, pr.id }
    vim.list_extend(argv, flags)
    argv[#argv + 1] = answer
    return argv
  end
end

--- Ask for one line, starting from the PR's `field`.
local function line(prompt, field)
  return {
    prompt = prompt,
    default = field and function(pr)
      return pr[field]
    end,
  }
end

--- Ask for markdown, starting from the PR's `field`.
local function editor(prompt, field)
  return {
    prompt = prompt,
    default = field and function(pr)
      return pr[field]
    end,
    multiline = true,
  }
end

local pr_menu = record_actions.menu("remote", {
  id = function(pr)
    return pr.number
  end,
  title = function(pr)
    return pr.title
  end,
  actions = {
    {
      text = "󰿄 Checkout",
      hl = HL.ok,
      kind = "local",
      reads_github = true,
      argv = pr_cmd("checkout"),
      info = "Checking out ",
      success = "Checked out: ",
      failed = "Failed to checkout: ",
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
          reads_github = true,
          failed_label = "Failed to checkout for diff: ",
          after = function()
            -- the local base branch may be behind, or not there at all
            pr.repo.change("local", { "git", "fetch", "origin", pr.baseRefName }, {
              quiet = true,
              failed_label = "Failed to fetch the base branch: ",
              after = function()
                pr.repo.diff("origin/" .. pr.baseRefName .. "...HEAD")
              end,
            })
          end,
        })
      end,
    },
    {
      text = " Merge",
      hl = HL.warn,
      argv = pr_cmd("merge", "--merge"),
      info = "Merging ",
      success = "Merged: ",
      failed = "Failed to merge: ",
    },
    {
      text = " Merge squash",
      hl = HL.warn,
      argv = pr_cmd("merge", "--squash"),
      info = "Squash merging ",
      success = "Squash merged: ",
      failed = "Failed to squash merge: ",
    },
    {
      text = " Approve",
      hl = HL.ok,
      argv = pr_cmd("review", "--approve"),
      success = "Approved: ",
      failed = "Failed to approve: ",
    },
    {
      text = " Comment",
      hl = HL.ident,
      ask = editor("  Comment — <C-CR> confirm "),
      argv = pr_cmd("comment", "--body"),
      success = "Comment added to: ",
      failed = "Failed to add comment: ",
    },
    {
      text = " Edit title",
      hl = HL.ident,
      ask = line("  Edit title ", "title"),
      argv = pr_cmd("edit", "--title"),
      success = "Title updated: ",
      failed = "Failed to update title: ",
    },
    {
      text = " Edit body",
      hl = HL.ident,
      ask = editor("  PR Body — <C-CR> confirm ", "body"),
      allow_empty = true,
      argv = pr_cmd("edit", "--body"),
      success = "Body updated: ",
      failed = "Failed to update body: ",
    },
    {
      text = " Add reviewers",
      hl = HL.ident,
      ask = function(pr, reply)
        pr.repo.pick_reviewers("󰭖 Add reviewers · " .. ("#" .. pr.id), reply)
      end,
      argv = pr_cmd("edit", "--add-reviewer"),
      success = "Reviewers updated: ",
      failed = "Failed to update reviewers: ",
    },
    {
      text = " Close PR",
      hl = HL.err,
      argv = pr_cmd("close"),
      info = "Closing ",
      success = "Closed: ",
      failed = "Failed to close: ",
    },
    {
      text = " Convert to draft",
      hl = HL.muted,
      argv = pr_cmd("ready", "--undo"),
      success = "Converted to draft: ",
      failed = "Failed to convert to draft: ",
    },
    {
      text = " Ready to review",
      hl = HL.ok,
      argv = pr_cmd("ready"),
      success = "Marked ready for review: ",
      failed = "Failed to mark ready: ",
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
      ask = editor("  Request changes — <C-CR> confirm "),
      argv = pr_cmd("review", "--request-changes", "--body"),
      success = "Requested changes: ",
      failed = "Failed to request changes: ",
    },
    {
      text = " Add label",
      hl = HL.ident,
      ask = line("  Labels "),
      argv = pr_cmd("edit", "--add-label"),
      success = "Label(s) added: ",
      failed = "Failed to add label: ",
    },
    {
      text = "󰑓 Reopen",
      hl = HL.ok,
      argv = pr_cmd("reopen"),
      success = "Reopened: ",
      failed = "Failed to reopen: ",
    },
  },
})

local function show_pr_actions(pr_item)
  local pr = pr_item._pr
  local ctx, show = pr_menu(pr)

  pr_data.unresolved(ctx.repo, pr.number, function(count)
    local title, title_hl = pr_data.title(pr, count)

    -- reuse the preview already rendered by format_pr_items
    show({
      title = { { title, title_hl } },
      width = 0.8,
      height = 0.65,
      preview = "preview",
      show_preview = true,
    }, pr_item.preview)
  end)
end

local filter_items = require("config.features.git.filter_items")

-- `gh pr list` takes these as search words, on top of the ones the picked preset has
local filter_form = pickers.field_filters(" PR filters ", {
  { key = "search", label = "Search" },
  { key = "author", label = "Author", items = filter_items.authors, kind = "list" },
  { key = "label", label = "Label", items = filter_items.labels, kind = "list", strict = true },
  { key = "base", label = "Base", items = filter_items.branches, kind = "choice" },
}, function(filter, values)
  local words = {}

  local preset = filter.search or ""

  -- GitHub would add the typed authors to the preset's own, not narrow it
  if values.author then
    preset = vim.trim((preset:gsub("author:%S+", "")))
  end

  for _, word in ipairs({ preset, values.search or "" }) do
    if word ~= "" then
      words[#words + 1] = word
    end
  end

  -- GitHub reads repeated authors, and labels joined by commas, as "any of these"
  for _, author in ipairs(vim.split(values.author or "", ",", { trimempty = true })) do
    words[#words + 1] = ('author:"%s"'):format(author)
  end

  if values.label then
    words[#words + 1] = 'label:"' .. values.label:gsub(",", '","') .. '"'
  end

  if values.base then
    words[#words + 1] = ('base:"%s"'):format(values.base)
  end

  filter.search = table.concat(words, " ")

  return filter
end, require("config.cache").root)

local open_gh_pr = pickers.resource_list({
  name = "PRs",
  notify = notify_opts,
  source = pickers.cached(pr_data),
  filters = PR_FILTERS,
  filter_form = filter_form,
  title = "  PRs",
  layout = { fullscreen = true, preview = true, preview_ratio = 0.5 },
  items = pr_data.items,
  format = function(item, _)
    return pr_data.row(item._pr)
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
