-- GitHub CLI operations (PR picker and actions, create PR, account switching)
local utils = require("config.utils")
local exec_async = utils.exec_async
local custom_layout = utils.custom_layout
local custom_input = utils.custom_input
local make_refresh_action = utils.make_refresh_action
local HL = utils.HL
local cache = require("config.cache")
local snacks = require("snacks")
local shared = require("config.git-functions.utils")
local notify_opts = shared.notify_opts
local GH_TTL_MS = shared.GH_TTL_MS
local fetch_current_branch = shared.fetch_current_branch
local invalidate_current_branch = shared.invalidate_current_branch
local fetch_current_login = shared.fetch_current_login
local with_ssh_passphrase = shared.with_ssh_passphrase
local get_branches = shared.get_branches

local M = {}

local get_gh_accounts = cache.wrap("gh.accounts", GH_TTL_MS, function(callback)
  utils.run({ "gh", "auth", "status" }, {}, function(result)
    if result.code ~= 0 then
      vim.notify(
        "Failed to get GitHub accounts: " .. (result.stderr or "unknown error"),
        vim.log.levels.ERROR,
        notify_opts
      )

      callback(nil)
      return
    end

    local seen = {}
    local accounts = {}

    for line in (result.stdout or ""):gmatch("[^\r\n]+") do
      local account = line:match(" account (%S+) %(")

      if account and not seen[account] then
        seen[account] = true
        table.insert(accounts, account)
      end
    end

    if #accounts == 0 then
      vim.notify("No GitHub accounts found", vim.log.levels.WARN, notify_opts)
      callback(nil)
      return
    end

    callback(accounts)
  end)
end)

local fetch_repo_name = cache.wrap("gh.repo_name", GH_TTL_MS, function(callback)
  utils.run({ "gh", "repo", "view", "--json", "nameWithOwner", "-q", ".nameWithOwner" }, {}, function(result)
    if result.code ~= 0 then
      vim.notify(
        "Failed to get repo name (gh repo view, exit " .. result.code .. "): " .. vim.trim(result.stderr or ""),
        vim.log.levels.ERROR,
        notify_opts
      )
      callback(nil)
      return
    end

    callback(result.stdout:gsub("\n", ""))
  end)
end)

local fetch_collaborators = cache.wrap("gh.collaborators", GH_TTL_MS, function(callback)
  fetch_repo_name(function(repo)
    if not repo then
      callback(nil)
      return
    end

    utils.run({ "gh", "api", "repos/" .. repo .. "/collaborators", "--jq", ".[].login" }, {}, function(collab_result)
      if collab_result.code ~= 0 then
        -- 403 = no push access; collaborators list unavailable, not an error
        if (collab_result.stderr or ""):find("HTTP 403", 1, true) then
          callback({})
          return
        end

        vim.notify(
          "Failed to get collaborators of "
            .. repo
            .. " (gh api, exit "
            .. collab_result.code
            .. "): "
            .. vim.trim(collab_result.stderr or ""),
          vim.log.levels.ERROR,
          notify_opts
        )
        callback(nil)
        return
      end

      local items = {}

      for line in collab_result.stdout:gmatch("[^\r\n]+") do
        table.insert(items, { text = line })
      end

      callback(items)
    end)
  end)
end)

local function prompt_body(default_lines, callback)
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].filetype = "markdown"

  if default_lines and #default_lines > 0 then
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, default_lines)
  end

  local ui = vim.api.nvim_list_uis()[1] or { width = 120, height = 40 }
  local width = math.floor(ui.width * 0.8)
  local height = math.floor(ui.height * 0.7)

  local win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    width = width,
    height = height,
    row = math.floor((ui.height - height) / 2),
    col = math.floor((ui.width - width) / 2),
    style = "minimal",
    border = "rounded",
    title = "  PR Body — <C-CR> confirm ",
    title_pos = "center",
  })

  vim.cmd("startinsert")

  local done = false

  local function finish(submit)
    if done then
      return
    end

    done = true

    local body = ""

    if submit then
      local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
      body = table.concat(lines, "\n")
    end

    if vim.api.nvim_win_is_valid(win) then
      vim.api.nvim_win_close(win, true)
    end

    callback(body)
  end

  local map_opts = { buffer = buf, nowait = true, silent = true }

  vim.keymap.set({ "n", "i" }, "<C-CR>", function()
    finish(true)
  end, map_opts)

  vim.keymap.set("n", "q", function()
    finish(false)
  end, map_opts)
end

local function select_reviewers(title, callback)
  if not cache.is_cached("gh.collaborators") then
    vim.notify("Loading reviewers...", vim.log.levels.INFO, notify_opts)
  end

  local function show_picker(items)
    if not items then
      vim.notify("Failed to load reviewers (see error above for cause)", vim.log.levels.ERROR, notify_opts)
      callback("")
      return
    end

    snacks.picker.pick({
      finder = function()
        return items
      end,
      format = function(item, _)
        return { { item.text, "Function" } }
      end,
      layout = custom_layout({
        title = { { title or "  Select reviewers ", "Function" } },
        width = 0.3,
      }),
      multi = { "confirm" },
      win = {
        input = {
          keys = {
            ["<Tab>"] = { "select_and_clear", mode = { "i", "n" } },
          },
        },
      },
      confirm = function(picker)
        local selected = picker:selected()
        local reviewers = {}

        for _, sel in ipairs(selected) do
          table.insert(reviewers, sel.text)
        end

        picker:close()

        vim.schedule(function()
          callback(table.concat(reviewers, ","))
        end)
      end,
    })
  end

  fetch_collaborators(show_picker)
end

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
  utils.form({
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
      { key = "title", icon = "", label = "Title", value = defaults.title, hint = "pull request title", required = true },
      {
        key = "reviewers",
        icon = "󰭖",
        label = "Reviewers",
        hint = "<Tab> to choose reviewers",
        compact = true,
        items = function(cb)
          fetch_collaborators(function(collabs)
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

local PR_FILTERS = {
  { name = "All open", search = "" },
  { name = "My PRs", search = "author:@me" },
  { name = "Review requested", search = "user-review-requested:@me" },
}

local pr_filter_idx = 1

local PR_TTL_MS = 5 * 60 * 1000 -- 5m

local MERGE_STATE_ICONS = {
  CLEAN = "",
  DIRTY = "󰄰",
  BEHIND = "󰄰",
  BLOCKED = "",
  UNSTABLE = "󰄰",
  DRAFT = "󰄰",
  UNKNOWN = "󰄰",
}

local REVIEW_DECISION_ICONS = {
  APPROVED = " ",
  CHANGES_REQUESTED = " ",
  REVIEW_REQUIRED = " ",
}

local function make_pr_fetcher(filter)
  return function(callback)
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

    utils.system_async(cmd, notify_opts, "Failed to list PRs", function(out)
      return utils.safe_json_decode(out, "Failed to parse PR list", notify_opts)
    end)(callback)
  end
end

local function pr_cache_key(f)
  return "gh.prs." .. (f.search ~= "" and f.search or "all")
end

local gh_pr_fetchers = cache.wrap_filters(PR_FILTERS, PR_TTL_MS, pr_cache_key, make_pr_fetcher)

local function get_gh_prs(filter, callback)
  local key = pr_cache_key(filter)

  if not cache.is_cached(key) then
    vim.notify("Loading PRs...", vim.log.levels.INFO, notify_opts)
  end

  gh_pr_fetchers[key](callback)
end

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

local PR_STATE_BADGES = {
  CLEAN = "> ✅ **CLEAN**",
  DIRTY = "> ❌ **DIRTY**",
  BLOCKED = "> ⛔ **BLOCKED**",
  BEHIND = "> ⬇  **BEHIND**",
  UNSTABLE = "> ⚠  **UNSTABLE**",
}

local PR_REVIEW_BADGES = {
  APPROVED = "✅ APPROVED",
  CHANGES_REQUESTED = "❌ CHANGES REQUESTED",
  REVIEW_REQUIRED = "⏳ REVIEW REQUIRED",
}

local REVIEW_STATE_BADGES = {
  APPROVED = "✅ **approved**",
  CHANGES_REQUESTED = "❌ **requested changes**",
  COMMENTED = "💬 reviewed",
  DISMISSED = "⊘ dismissed",
}

local function one_line(text, limit)
  local s = (text or ""):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")

  if s == "" then
    return nil
  end

  if #s > limit then
    s = s:sub(1, limit - 1) .. "…"
  end

  return s
end

local function format_pr_activity(pr)
  local lines = {}

  for _, r in ipairs(pr.reviews or {}) do
    if r.state and r.state ~= "PENDING" then
      local who = r.author and r.author.login or "?"
      local badge = REVIEW_STATE_BADGES[r.state] or r.state
      table.insert(lines, string.format("- %s — **%s**", badge, who))

      local body = one_line(r.body, 100)

      if body then
        table.insert(lines, "  > " .. body)
      end
    end
  end

  if pr.reviewRequests and #pr.reviewRequests > 0 then
    local names = vim.tbl_map(function(rr)
      return rr.login or rr.name or rr.slug or "?"
    end, pr.reviewRequests)

    table.insert(lines, "- ⏳ **review requested:** " .. table.concat(names, ", "))
  end

  for _, c in ipairs(pr.comments or {}) do
    local who = c.author and c.author.login or "?"
    table.insert(lines, string.format("- 💬 **%s:** %s", who, one_line(c.body, 100) or ""))
  end

  if #lines == 0 then
    return "_No reviews or comments yet_"
  end

  return table.concat(lines, "\n")
end

local function count_approvals(pr)
  local latest = {}

  for _, r in ipairs(pr.reviews or {}) do
    if r.author and (r.state == "APPROVED" or r.state == "CHANGES_REQUESTED" or r.state == "DISMISSED") then
      latest[r.author.login] = r.state
    end
  end

  local n = 0

  for _, state in pairs(latest) do
    if state == "APPROVED" then
      n = n + 1
    end
  end

  return n
end

local function format_pr_items(prs)
  local items = {}

  for _, pr in ipairs(prs) do
    local draft_icon = pr.isDraft and " " or " "
    local review_icon = REVIEW_DECISION_ICONS[pr.reviewDecision or ""] or " "
    local merge_icon = MERGE_STATE_ICONS[pr.mergeStateStatus or ""] or "?"

    local labels_str = #pr.labels > 0
        and table.concat(
          vim.tbl_map(function(l)
            return l.name
          end, pr.labels),
          ", "
        )
      or "—"

    local state_str = PR_STATE_BADGES[pr.mergeStateStatus or ""]
      or ("> ❓ **" .. (pr.mergeStateStatus or "UNKNOWN") .. "**")

    local approvals = count_approvals(pr)
    local approval_suffix = (pr.reviewDecision == "APPROVED" and approvals > 0) and (" (" .. approvals .. ")") or ""
    local review_str = (PR_REVIEW_BADGES[pr.reviewDecision or ""] or "💬 no review") .. approval_suffix
    local draft_str = pr.isDraft and "  ·  📝 **DRAFT**" or ""
    local status_line = state_str .. "  ·  " .. review_str .. draft_str

    local preview_text = string.format(
      "%s\n\n# #%d %s\n\n**Author:** %s  **Branch:** `%s` → `%s`\n**Merge:** %s (%s)  **Review:** %s\n**Labels:** %s\n**+%d -%d** (%d files)\n\n## 󰆈 Activity\n\n%s\n\n---\n\n%s",
      status_line,
      pr.number,
      pr.title,
      pr.author.login,
      pr.headRefName,
      pr.baseRefName,
      pr.mergeStateStatus or "UNKNOWN",
      pr.mergeable or "UNKNOWN",
      (pr.reviewDecision or "none") .. approval_suffix,
      labels_str,
      pr.additions,
      pr.deletions,
      pr.changedFiles,
      format_pr_activity(pr),
      pr.body ~= "" and pr.body or "_No description_"
    )

    table.insert(items, {
      text = string.format(
        "%s %s %s #%-5d %-38s  %-20s  %s",
        draft_icon,
        review_icon,
        merge_icon,
        pr.number,
        pr.title:sub(1, 36),
        pr.headRefName:sub(1, 18),
        pr.author.login
      ),
      _pr = pr,
      preview = { text = preview_text, ft = "markdown" },
    })
  end

  return items
end

local pr_mutate_success = function()
  cache.invalidate_pattern("gh.prs")
end

local PR_ACTIONS = {
  { text = "󰿄 Checkout", key = "checkout", hl = HL.ok },
  { text = "󰊯 Open browser", key = "browser", hl = HL.info },
  { text = " Copy URL", key = "copy_url", hl = HL.info },
  { text = " View diff", key = "diff", hl = HL.info },
  { text = " Merge", key = "merge", hl = HL.warn },
  { text = " Merge squash", key = "squash", hl = HL.warn },
  { text = " Approve", key = "approve", hl = HL.ok },
  { text = " Comment", key = "comment", hl = HL.ident },
  { text = " Edit title", key = "edit_title", hl = HL.ident },
  { text = " Edit body", key = "edit_body", hl = HL.ident },
  { text = " Edit reviewers", key = "edit_reviewers", hl = HL.ident },
  { text = " Close PR", key = "close", hl = HL.err },
  { text = " Convert to draft", key = "to_draft", hl = HL.muted },
  { text = " Ready to review", key = "ready", hl = HL.ok },
  { text = " View checks", key = "checks", hl = HL.info },
  { text = " Request changes", key = "request_changes", hl = HL.err },
  { text = " Add label", key = "add_label", hl = HL.ident },
  { text = "󰑓 Reopen", key = "reopen", hl = HL.ok },
}

local function handle_pr_action(action_key, pr)
  local id = tostring(pr.number)
  local pr_num = "#" .. id
  local label = pr_num .. " " .. pr.title

  if action_key == "checkout" then
    with_ssh_passphrase(function(env, cleanup)
      exec_async({ "gh", "pr", "checkout", id }, {
        notify = notify_opts,
        env = env,
        info_label = "Checking out " .. label .. "...",
        success_label = "Checked out: " .. label,
        failed_label = "Failed to checkout: ",
        on_success = function()
          invalidate_current_branch()
          cleanup()
        end,
        on_failure = cleanup,
      })
    end)
  elseif action_key == "browser" then
    exec_async({ "gh", "pr", "view", id, "--web" }, {
      notify = notify_opts,
      suppress_notify = true,
      failed_label = "Failed to open browser: ",
    })
  elseif action_key == "diff" then
    exec_async({ "gh", "pr", "checkout", id }, {
      notify = notify_opts,
      suppress_notify = true,
      failed_label = "Failed to checkout for diff: ",
      on_success = function()
        invalidate_current_branch()
        vim.schedule(function()
          vim.cmd("DiffviewOpen " .. pr.baseRefName .. "...HEAD")
        end)
      end,
    })
  elseif action_key == "merge" then
    exec_async({ "gh", "pr", "merge", id, "--merge" }, {
      notify = notify_opts,
      info_label = "Merging " .. label .. "...",
      success_label = "Merged: " .. label,
      failed_label = "Failed to merge: ",
      on_success = pr_mutate_success,
    })
  elseif action_key == "squash" then
    exec_async({ "gh", "pr", "merge", id, "--squash" }, {
      notify = notify_opts,
      info_label = "Squash merging " .. label .. "...",
      success_label = "Squash merged: " .. label,
      failed_label = "Failed to squash merge: ",
      on_success = pr_mutate_success,
    })
  elseif action_key == "approve" then
    exec_async({ "gh", "pr", "review", id, "--approve" }, {
      notify = notify_opts,
      success_label = "Approved: " .. label,
      failed_label = "Failed to approve: ",
      on_success = pr_mutate_success,
    })
  elseif action_key == "comment" then
    prompt_body({}, function(body)
      if body == "" then
        return
      end
      exec_async({ "gh", "pr", "comment", id, "--body", body }, {
        notify = notify_opts,
        success_label = "Comment added to: " .. label,
        failed_label = "Failed to add comment: ",
      })
    end)
  elseif action_key == "edit_title" then
    custom_input("  Edit title ", { default = pr.title }, function(title)
      if not title or title == "" then
        return
      end
      exec_async({ "gh", "pr", "edit", id, "--title", title }, {
        notify = notify_opts,
        success_label = "Title updated: " .. label,
        failed_label = "Failed to update title: ",
        on_success = pr_mutate_success,
      })
    end)
  elseif action_key == "edit_body" then
    local default_lines = vim.split(pr.body or "", "\n", { plain = true })
    prompt_body(default_lines, function(body)
      exec_async({ "gh", "pr", "edit", id, "--body", body }, {
        notify = notify_opts,
        success_label = "Body updated: " .. label,
        failed_label = "Failed to update body: ",
        on_success = pr_mutate_success,
      })
    end)
  elseif action_key == "edit_reviewers" then
    select_reviewers("󰭖 Edit reviewers · " .. pr_num, function(reviewers)
      if reviewers == "" then
        return
      end
      exec_async({ "gh", "pr", "edit", id, "--add-reviewer", reviewers }, {
        notify = notify_opts,
        success_label = "Reviewers updated: " .. label,
        failed_label = "Failed to update reviewers: ",
        on_success = pr_mutate_success,
      })
    end)
  elseif action_key == "close" then
    exec_async({ "gh", "pr", "close", id }, {
      notify = notify_opts,
      info_label = "Closing " .. label .. "...",
      success_label = "Closed: " .. label,
      failed_label = "Failed to close: ",
      on_success = pr_mutate_success,
    })
  elseif action_key == "to_draft" then
    exec_async({ "gh", "pr", "ready", id, "--undo" }, {
      notify = notify_opts,
      success_label = "Converted to draft: " .. label,
      failed_label = "Failed to convert to draft: ",
      on_success = pr_mutate_success,
    })
  elseif action_key == "ready" then
    exec_async({ "gh", "pr", "ready", id }, {
      notify = notify_opts,
      success_label = "Marked ready for review: " .. label,
      failed_label = "Failed to mark ready: ",
      on_success = pr_mutate_success,
    })
  elseif action_key == "request_changes" then
    prompt_body({}, function(body)
      if body == "" then
        return
      end
      exec_async({ "gh", "pr", "review", id, "--request-changes", "--body", body }, {
        notify = notify_opts,
        success_label = "Requested changes: " .. label,
        failed_label = "Failed to request changes: ",
        on_success = pr_mutate_success,
      })
    end)
  elseif action_key == "checks" then
    utils.term_cmd("gh pr checks " .. id .. " --watch")
  elseif action_key == "add_label" then
    custom_input("  Labels ", {}, function(lbl)
      if not lbl or lbl == "" then
        return
      end
      exec_async({ "gh", "pr", "edit", id, "--add-label", lbl }, {
        notify = notify_opts,
        success_label = "Label(s) added: " .. label,
        failed_label = "Failed to add label: ",
        on_success = pr_mutate_success,
      })
    end)
  elseif action_key == "reopen" then
    exec_async({ "gh", "pr", "reopen", id }, {
      notify = notify_opts,
      success_label = "Reopened: " .. label,
      failed_label = "Failed to reopen: ",
      on_success = pr_mutate_success,
    })
  elseif action_key == "copy_url" then
    vim.fn.setreg("+", pr.url)
    vim.notify("Copied: " .. pr.url, vim.log.levels.INFO, notify_opts)
  end
end

local function show_pr_actions(pr)
  utils.run({ "gh", "pr", "view", tostring(pr.number), "--json", "reviewThreads" }, {}, function(result)
    local unresolved = 0

    if result.code == 0 then
      local ok, data = pcall(vim.json.decode, result.stdout or "{}")

      if ok and data and data.reviewThreads then
        for _, t in ipairs(data.reviewThreads) do
          if not t.isResolved and not t.isOutdated then
            unresolved = unresolved + 1
          end
        end
      end
    end

    local merge_icon = MERGE_STATE_ICONS[pr.mergeStateStatus or ""] or "?"
    local unresolved_str = unresolved > 0 and (" · " .. unresolved .. " unresolved 󰅺") or ""
    local title = string.format(" #%d · %s %s%s", pr.number, merge_icon, pr.mergeStateStatus or "?", unresolved_str)
    local title_hl = PR_STATE_HLS[pr.mergeStateStatus or ""] or HL.info

    if pr.isDraft then
      title_hl = HL.muted
    end

    local labels_str = #pr.labels > 0
        and table.concat(
          vim.tbl_map(function(l)
            return l.name
          end, pr.labels),
          ", "
        )
      or "—"

    local approvals = count_approvals(pr)
    local approval_suffix = (pr.reviewDecision == "APPROVED" and approvals > 0) and (" (" .. approvals .. ")") or ""

    local pr_preview = string.format(
      "# #%d %s\n\n**Author:** %s  **Branch:** `%s` → `%s`\n**Merge:** %s  **Review:** %s\n**Labels:** %s\n**+%d -%d** (%d files)\n\n## 󰆈 Activity\n\n%s\n\n---\n\n%s",
      pr.number,
      pr.title,
      pr.author.login,
      pr.headRefName,
      pr.baseRefName,
      pr.mergeStateStatus or "UNKNOWN",
      (pr.reviewDecision or "none") .. approval_suffix,
      labels_str,
      pr.additions,
      pr.deletions,
      pr.changedFiles,
      format_pr_activity(pr),
      pr.body ~= "" and pr.body or "_No description_"
    )

    local items = {}

    for _, a in ipairs(PR_ACTIONS) do
      table.insert(items, {
        text = a.text,
        key = a.key,
        hl = a.hl,
        preview = { text = pr_preview, ft = "markdown" },
      })
    end

    snacks.picker.pick({
      finder = function()
        return items
      end,
      format = function(item, _)
        return { { item.text, item.hl or "Normal" } }
      end,
      preview = "preview",
      layout = custom_layout({
        title = { { title, title_hl } },
        width = 0.8,
        height = 0.65,
        preview = true,
      }),
      confirm = function(picker, item)
        picker:close()

        if item then
          vim.schedule(function()
            handle_pr_action(item.key, pr)
          end)
        end
      end,
    })
  end)
end

local function open_gh_pr()
  local f = PR_FILTERS[pr_filter_idx]

  get_gh_prs(f, function(prs)
    if not prs then
      return
    end

    local items = format_pr_items(prs)

    snacks.picker.pick({
      finder = function()
        return items
      end,
      format = function(item, _)
        local pr = item._pr

        local status_hl = PR_STATE_HLS[pr.mergeStateStatus or ""] or HL.muted

        if pr.isDraft then
          status_hl = HL.muted
        end

        local review_hl = PR_REVIEW_HLS[pr.reviewDecision or ""] or HL.muted

        local draft_icon = pr.isDraft and " " or " "
        local review_icon = REVIEW_DECISION_ICONS[pr.reviewDecision] or " "
        local merge_icon = MERGE_STATE_ICONS[pr.mergeStateStatus] or "?"

        return {
          { draft_icon .. " ", status_hl },
          { merge_icon .. " ", status_hl },
          { string.format("%-5d ", pr.number), "DiagnosticInfo" },
          { string.format("%-55s  ", pr.title:sub(1, 55)), "Normal" },
          { review_icon .. " ", review_hl },
          { " " .. pr.author.login:sub(1, 25), "Function" },
        }
      end,
      preview = "preview",
      layout = custom_layout({
        title = { { "  PRs · " .. f.name, "DiagnosticInfo" } },
        fullscreen = true,
        preview = true,
        preview_ratio = 0.5,
      }),
      actions = {
        cycle_filter = function(picker)
          pr_filter_idx = pr_filter_idx % #PR_FILTERS + 1
          picker:close()
          vim.schedule(open_gh_pr)
        end,
        refresh = make_refresh_action(function()
          cache.invalidate_pattern("gh.prs")
        end, function(cb)
          get_gh_prs(PR_FILTERS[pr_filter_idx], cb)
        end, function(data)
          items = format_pr_items(data)
        end),
      },
      win = {
        input = {
          keys = {
            ["<C-o>"] = { "cycle_filter", mode = { "i", "n" }, desc = "Cycle PR filter" },
            ["<C-k>"] = { "refresh", mode = { "i", "n" }, desc = "Refresh PRs" },
          },
        },
      },
      confirm = function(picker, item)
        picker:close()

        if item then
          vim.schedule(function()
            show_pr_actions(item._pr)
          end)
        end
      end,
    })
  end)
end

function M.gh_pr_picker()
  shared.ensure_gh_account(open_gh_pr)
end

function M.gh_switch_account()
  if not cache.is_cached("gh.accounts") then
    vim.notify("Loading github accounts...", vim.log.levels.INFO, notify_opts)
  end

  get_gh_accounts(function(accounts)
    if not accounts then
      return
    end

    fetch_current_login(function(current_login)
      local filtered = vim.tbl_filter(function(account)
        return account ~= current_login
      end, accounts)

      if #filtered == 0 then
        vim.notify("No other GitHub accounts to switch to", vim.log.levels.INFO, notify_opts)
        return
      end

      local items = {}

      for _, account in ipairs(filtered) do
        table.insert(items, { text = account })
      end

      snacks.picker.pick({
        finder = function()
          return items
        end,
        format = function(item, _)
          return { { item.text, "Function" } }
        end,
        layout = custom_layout({
          title = { { "  GH Account (" .. current_login .. ") ", "DiagnosticWarn" } },
          width = 0.3,
        }),
        confirm = function(picker, item)
          picker:close()

          if not item then
            return
          end

          exec_async({ "gh", "auth", "switch", "-u", item.text }, {
            notify = notify_opts,
            info_label = "Switching to " .. item.text .. "...",
            success_label = "Switched to " .. item.text,
            failed_label = "Failed to switch account: ",
            on_success = function()
              cache.invalidate({ "gh.current_login" })
              cache.invalidate_pattern("gh.prs")
              cache.invalidate_pattern("gh.collaborators")
              fetch_collaborators(function() end)
            end,
          })
        end,
      })
    end)
  end)
end

function M.create_pr()
  shared.ensure_gh_account(function()
    M._create_pr_flow()
  end)
end

function M._create_pr_flow()
  local function push_diagnostics()
    local function run(cmd)
      local ok, res = pcall(function()
        return vim.system(cmd, { text = true, timeout = 8000 }):wait()
      end)

      if not ok or not res then
        return "(failed to run)"
      end

      local out = vim.trim((res.stderr or "") .. "\n" .. (res.stdout or ""))
      return out ~= "" and out or ("(no output, exit " .. res.code .. ")")
    end

    local url = vim.trim(run({ "git", "remote", "get-url", "origin" }))
    local host = url:match("^[^@]+@([^:]+):") or url:match("^ssh://[^@]*@?([^/:]+)")
    local lines = {
      "remote origin: " .. url,
      "branch: " .. run({ "git", "status", "-sb", "--porcelain" }):match("^[^\n]*"),
      "upstream: " .. run({ "git", "rev-parse", "--abbrev-ref", "@{u}" }),
      "ssh-add -l: " .. run({ "ssh-add", "-l" }),
    }

    if host then
      table.insert(lines, "ssh -T " .. host .. ": " .. run({ "ssh", "-T", "-o", "BatchMode=yes", "-o", "ConnectTimeout=5", host }))
    end

    vim.notify("Push diagnostics:\n" .. table.concat(lines, "\n"), vim.log.levels.WARN, notify_opts)
  end

  local function create_pr_with_gh(data)
    local args = { "gh", "pr", "create", "--base", data.base, "--head", data.target, "--title", data.title }

    table.insert(args, "--body")
    table.insert(args, data.body)

    if data.assignee ~= "" then
      table.insert(args, "--assignee")
      table.insert(args, data.assignee)
    end

    if data.reviewers ~= "" then
      table.insert(args, "--reviewer")
      table.insert(args, data.reviewers)
    end

    if data.label ~= "" then
      table.insert(args, "--label")
      table.insert(args, data.label)
    end

    local cmd_str = table.concat(args, " ")

    with_ssh_passphrase(function(env, cleanup)
      exec_async({ "git", "push", "-v", "-u", "origin", data.target }, {
        notify = notify_opts,
        env = env,
        suppress_notify = true,
        failed_label = "Failed to push branch: ",
        on_success = function()
          cleanup()

          shared.ensure_gh_account(function()
            vim.notify("PR Creating...", vim.log.levels.INFO, notify_opts)

            exec_async(args, {
              notify = notify_opts,
              success_label = "PR created successfully: ",
              failed_label = "Failed to create PR: ",
              on_success = function()
                vim.cmd("stopinsert")
                cache.evict_pattern("gh.prs")
                vim.schedule(open_gh_pr)
              end,
              on_failure = function()
                vim.notify("Command:\n" .. cmd_str, vim.log.levels.WARN, notify_opts)
              end,
            })
          end)
        end,
        on_failure = function()
          cleanup()
          push_diagnostics()
        end,
      })
    end)
  end

  local function git_out(args, cb)
    utils.run(args, { text = true }, function(res)
      cb(res.code == 0 and vim.trim(res.stdout or "") or "")
    end)
  end

  git_out({ "git", "log", "-1", "--pretty=%s" }, function(title)
    git_out({ "git", "symbolic-ref", "--short", "refs/remotes/origin/HEAD" }, function(ref)
      invalidate_current_branch() -- branch may have changed outside nvim
      fetch_current_branch(function(head)
        local base = ref:gsub("^origin/", "")

        if base == "" then
          base = "main"
        end

        if base == head then
          base = "" -- cannot open a PR into itself: let the user pick
        end

        prompt_pr_form({ target = head, base = base, title = title }, function(d)
          d.assignee = "@me"
          create_pr_with_gh(d)
        end)
      end)
    end)
  end)
end

function M.warm_gh_cache()
  get_gh_accounts(function() end)
  fetch_current_login(function() end)
  fetch_collaborators(function() end)
end

return M
