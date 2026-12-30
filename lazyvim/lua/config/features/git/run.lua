-- Workflow run data (as returned by `gh run list --json`) to picker items, rows and preview.
local HL = require("config.utils.input").HL
local text_utils = require("config.utils.text")

local M = {}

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
  if v == nil then
    return "N/A"
  end

  return tostring(v)
end

local function run_preview(run)
  local conclusion = run.conclusion
  local status_str = run.status or ""

  if conclusion and conclusion ~= "" then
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
    "sha:      " .. (run.headSha and run.headSha:sub(1, 10) or "N/A"),
    "created:  " .. safe_str(run.createdAt),
    "updated:  " .. safe_str(run.updatedAt),
  }, "\n")
end

function M.items(runs)
  local items = {}

  for _, run in ipairs(runs) do
    table.insert(items, {
      text = string.format(
        "%s     %s    %s",
        text_utils.fit(safe_str(run.displayTitle), 26),
        text_utils.fit(safe_str(run.headBranch), 15),
        safe_str(run.startedAt)
      ),
      _run = run,
      preview = { text = run_preview(run), ft = "text" },
    })
  end

  return items
end

function M.row(run)
  local conclusion = run.conclusion
  local hl = (conclusion and conclusion ~= "") and (CONCLUSION_HLS[conclusion] or HL.text) or HL.info
  local title_col = text_utils.fit(safe_str(run.displayTitle), 65) .. "     "
  local branch_col = text_utils.fit(safe_str(run.headBranch), 25) .. "  "
  local date_col = run.startedAt or ""
  return {
    { title_col, hl },
    { branch_col, "Function" },
    { date_col, "Comment" },
  }
end

return M
