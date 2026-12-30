-- A read-only summary of the account.
local api = require("config.features.hackerrank.api")
local hackerrank = require("config.features.hackerrank")
local result = require("config.features.hackerrank.result")

local M = {}

local LOADING_ID = "hackerrank_account"

local function loaded()
  require("snacks").notifier.hide(LOADING_ID)
end

local function section(lines, title, headers, rows)
  if #rows > 0 then
    vim.list_extend(lines, { "", "## " .. title, "" })
    vim.list_extend(lines, result.grid(headers, rows))
  end
end

---@param data { profile?: table, badges?: table, tracks?: table, recent?: table, submissions?: table }
---@return string[]
function M.lines(data)
  local profile = data.profile and data.profile.model or {}
  local lines = { "# " .. (profile.username or "HackerRank") }

  section(
    lines,
    "Badges",
    { "badge", "stars", "solved", "rank" },
    vim.tbl_map(function(badge)
      return {
        badge.badge_name,
        ("%s/%s ★"):format(badge.stars, badge.total_stars),
        ("%s/%s"):format(badge.solved, badge.total_challenges),
        badge.hacker_rank,
      }
    end, data.badges and data.badges.models or {})
  )

  local scores = {}

  for _, track in ipairs(data.tracks or {}) do
    local practice = track.practice or {}

    if (practice.score or 0) > 0 then
      scores[#scores + 1] = { track.name, ("%.0f"):format(practice.score), practice.rank }
    end
  end

  section(lines, "Scores", { "track", "score", "rank" }, scores)

  section(
    lines,
    "Recently solved",
    { "challenge", "solved on" },
    vim.tbl_map(function(challenge)
      return { challenge.name, (challenge.created_at or ""):sub(1, 10) }
    end, data.recent and data.recent.models or {})
  )

  section(
    lines,
    "Recent submissions",
    { "challenge", "language", "status", "when" },
    vim.tbl_map(function(submission)
      return {
        submission.challenge and submission.challenge.name or "?",
        submission.language,
        submission.status,
        ("%s ago"):format(submission.time_ago),
      }
    end, data.submissions and data.submissions.models or {})
  )

  return lines
end

local function show(lines, in_new_tab)
  local buf = vim.api.nvim_create_buf(false, true)

  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].filetype = "markdown"
  vim.bo[buf].modifiable = false
  vim.bo[buf].bufhidden = "wipe"
  result.frame(buf)

  local win

  if in_new_tab then
    vim.cmd("tab sbuffer " .. buf)
    win = vim.api.nvim_get_current_win()
  else
    win = vim.api.nvim_open_win(buf, true, { split = "right", win = -1 })
  end

  -- wrapped or concealed text would break a table
  vim.wo[win][0].wrap = false
  vim.wo[win][0].conceallevel = 0
  vim.keymap.set("n", "q", "<cmd>close<cr>", { buffer = buf })
end

function M.open()
  -- a problem already fills its tab; asked now, before the answer finds another one
  local in_new_tab = require("config.features.hackerrank.problem").shown_here()

  vim.notify("Loading account...", vim.log.levels.INFO, { title = "HackerRank", id = LOADING_ID, timeout = false })

  api.me(function(me, me_err)
    if not me then
      loaded()
      return hackerrank.report(me_err)
    end

    local user = vim.uri_encode(me.username, "rfc3986")
    local paths = {
      profile = "/hackers/" .. user .. "/profile",
      badges = "/rest/hackers/" .. user .. "/badges",
      tracks = "/rest/hackers/" .. user .. "/scores_elo",
      recent = "/rest/hackers/" .. user .. "/recent_challenges?limit=5&response_version=v2",
      submissions = "/submissions/?offset=0&limit=5",
    }
    local data, pending, failed = {}, vim.tbl_count(paths), {}

    -- a section whose request fails is left out, and said so
    for name, path in pairs(paths) do
      api.request("GET", path, nil, function(response, err)
        data[name] = response
        pending = pending - 1

        if err then
          failed[#failed + 1] = name
        end

        if pending == 0 then
          loaded()

          if #failed > 0 then
            hackerrank.notify("Could not load: " .. table.concat(failed, ", "), vim.log.levels.WARN)
          end

          show(M.lines(data), in_new_tab)
        end
      end)
    end
  end)
end

return M
