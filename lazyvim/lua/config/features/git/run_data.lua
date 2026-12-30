-- Workflow runs: the cached list, one per repo and filter, and how a run is shown. What is fetched
-- and what is read of it are side by side here.
local repo_gh = require("config.features.git.repo_gh")
local HL = require("config.utils.input").HL
local text_utils = require("config.utils.text")

local RUNS_TTL_MS = 5 * 60 * 1000 -- 5m

local FIELDS = {
  "databaseId",
  "displayTitle",
  "headBranch",
  "status",
  "conclusion",
  "workflowName",
  "event",
  "createdAt",
  "updatedAt",
  "number",
  "headSha",
  "startedAt",
  "url",
}

local function fetch(callback, root, filter)
  local args = { "run", "list", "--limit", "30", "--json", table.concat(FIELDS, ",") }

  if filter.status then
    vim.list_extend(args, { "--status", filter.status })
  end

  for _, name in ipairs({ "branch", "workflow", "user" }) do
    if filter[name] then
      vim.list_extend(args, { "--" .. name, filter[name] })
    end
  end

  repo_gh.json(args, root, callback)
end

local M = repo_gh.resource({
  name = "gh.runs",
  label = "runs",
  ttl = RUNS_TTL_MS,
  key = function(filter)
    return table.concat(
      { filter.status or "recent", filter.branch or "", filter.workflow or "", filter.user or "" },
      "\n"
    )
  end,
  fetch = fetch,
})

M.FIELDS = FIELDS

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
