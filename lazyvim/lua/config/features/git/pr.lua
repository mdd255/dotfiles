-- Pull request data (as returned by `gh pr list --json`) to picker items and preview.
local HL = require("config.utils.input").HL
local text_utils = require("config.utils.text")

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

local STATE_HLS = {
  CLEAN = HL.ok,
  DIRTY = HL.err,
  BLOCKED = HL.err,
  BEHIND = HL.warn,
  UNSTABLE = HL.warn,
}

local REVIEW_HLS = {
  APPROVED = HL.ok,
  CHANGES_REQUESTED = HL.err,
  REVIEW_REQUIRED = HL.warn,
}

local function one_line(text, limit)
  local s = (text or ""):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")

  if s == "" then
    return nil
  end

  return text_utils.head(s, limit)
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

local function icons(pr)
  local draft_icon = pr.isDraft and " " or " "
  local review_icon = REVIEW_DECISION_ICONS[pr.reviewDecision or ""] or " "
  local merge_icon = MERGE_STATE_ICONS[pr.mergeStateStatus or ""] or "?"

  return draft_icon, review_icon, merge_icon
end

--- Highlighted chunks of a PR's line in the list.
function M.row(pr)
  local status_hl = STATE_HLS[pr.mergeStateStatus or ""] or HL.muted

  if pr.isDraft then
    status_hl = HL.muted
  end

  local review_hl = REVIEW_HLS[pr.reviewDecision or ""] or HL.muted
  local draft_icon, review_icon, merge_icon = icons(pr)

  return {
    { draft_icon .. " ", status_hl },
    { merge_icon .. " ", status_hl },
    { string.format("%-5d ", pr.number), "DiagnosticInfo" },
    { text_utils.fit(pr.title, 55) .. "  ", "Normal" },
    { review_icon .. " ", review_hl },
    { " " .. pr.author.login:sub(1, 25), "Function" },
  }
end

--- Title of a PR's action menu, and its highlight.
---@param unresolved integer? open review threads, nil when they could not be read
function M.title(pr, unresolved)
  local _, _, merge_icon = icons(pr)
  local unresolved_str = unresolved ~= 0 and (" · " .. (unresolved or "?") .. " unresolved 󰅺") or ""
  local title = string.format(" #%d · %s %s%s", pr.number, merge_icon, pr.mergeStateStatus or "?", unresolved_str)
  local hl = STATE_HLS[pr.mergeStateStatus or ""] or HL.info

  if pr.isDraft then
    hl = HL.muted
  end

  return title, hl
end

local function format_pr_items(prs)
  local items = {}

  for _, pr in ipairs(prs) do
    local draft_icon, review_icon, merge_icon = icons(pr)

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
        "%s %s %s #%-5d %s    %s    %s",
        draft_icon,
        review_icon,
        merge_icon,
        pr.number,
        text_utils.fit(pr.title, 36),
        text_utils.fit(pr.headRefName, 18),
        pr.author.login
      ),
      _pr = pr,
      preview = { text = preview_text, ft = "markdown" },
    })
  end

  return items
end

M.count_approvals = count_approvals
M.items = format_pr_items

---Count the open, current review threads in a GraphQL `reviewThreads` response.
---@param json string
---@return integer? nil when the response holds no threads to count
function M.unresolved_threads(json)
  local ok, data = pcall(vim.json.decode, json or "")
  local nodes = ok and vim.tbl_get(data, "data", "repository", "pullRequest", "reviewThreads", "nodes")
  if not nodes then
    return nil
  end

  local count = 0

  for _, thread in ipairs(nodes) do
    if not thread.isResolved and not thread.isOutdated then
      count = count + 1
    end
  end

  return count
end

return M
