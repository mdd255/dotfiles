-- Pull request data (as returned by `gh pr list --json`) to picker items and preview.
local M = {}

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

M.MERGE_STATE_ICONS = MERGE_STATE_ICONS
M.REVIEW_DECISION_ICONS = REVIEW_DECISION_ICONS
M.count_approvals = count_approvals
M.items = format_pr_items

---Count the open, current review threads in a GraphQL `reviewThreads` response.
---@param json string
---@return integer
function M.unresolved_threads(json)
  local ok, data = pcall(vim.json.decode, json or "")
  local nodes = ok and vim.tbl_get(data, "data", "repository", "pullRequest", "reviewThreads", "nodes")
  local count = 0

  for _, thread in ipairs(nodes or {}) do
    if not thread.isResolved and not thread.isOutdated then
      count = count + 1
    end
  end

  return count
end

--- Base branch offered for a new PR, from origin's default ref ("" when unknown).
--- Empty when that is the head itself: a PR cannot go into its own branch.
function M.default_base(origin_ref, head)
  local base = origin_ref:gsub("^origin/", "")

  if base == "" then
    base = "main"
  end

  return base == head and "" or base
end

--- False only when origin already has the head branch at the same commit.
---@param local_sha string "" when the branch could not be resolved
---@param ls_remote string output of `git ls-remote --heads`
function M.needs_push(local_sha, ls_remote)
  return local_sha == "" or local_sha ~= ls_remote:match("^(%x+)")
end

--- Argv of `gh pr create` for the submitted form.
function M.create_args(data)
  local args = { "gh", "pr", "create", "--base", data.base, "--head", data.target, "--title", data.title }
  vim.list_extend(args, { "--body", data.body })

  for _, key in ipairs({ "assignee", "reviewers", "label" }) do
    if data[key] ~= "" then
      vim.list_extend(args, { key == "reviewers" and "--reviewer" or "--" .. key, data[key] })
    end
  end

  return args
end

return M
