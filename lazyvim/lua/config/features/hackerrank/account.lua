-- A read-only summary of the account.
local api = require("config.features.hackerrank.api")
local hackerrank = require("config.features.hackerrank")

local M = {}

local function section(lines, title, rows)
  if #rows > 0 then
    vim.list_extend(lines, { "", "## " .. title, "" })
    vim.list_extend(lines, rows)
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
    vim.tbl_map(function(badge)
      return ("- %s  %s/%s ★  solved %s/%s  rank %s"):format(
        badge.badge_name,
        badge.stars,
        badge.total_stars,
        badge.solved,
        badge.total_challenges,
        badge.hacker_rank
      )
    end, data.badges and data.badges.models or {})
  )

  local scores = {}

  for _, track in ipairs(data.tracks or {}) do
    local practice = track.practice or {}

    if (practice.score or 0) > 0 then
      scores[#scores + 1] = ("- %s  score %.0f  rank %s"):format(track.name, practice.score, practice.rank)
    end
  end

  section(lines, "Scores", scores)

  section(
    lines,
    "Recently solved",
    vim.tbl_map(function(challenge)
      return ("- %s  %s"):format(challenge.name, (challenge.created_at or ""):sub(1, 10))
    end, data.recent and data.recent.models or {})
  )

  section(
    lines,
    "Recent submissions",
    vim.tbl_map(function(submission)
      return ("- %s  %s  %s  %s ago"):format(
        submission.challenge and submission.challenge.name or "?",
        submission.language,
        submission.status,
        submission.time_ago
      )
    end, data.submissions and data.submissions.models or {})
  )

  return lines
end

local function show(lines)
  local buf = vim.api.nvim_create_buf(false, true)

  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].filetype = "markdown"
  vim.bo[buf].modifiable = false
  vim.bo[buf].bufhidden = "wipe"
  vim.api.nvim_open_win(buf, true, { split = "right", win = -1 })
  vim.keymap.set("n", "q", "<cmd>close<cr>", { buffer = buf })
end

function M.open()
  api.request("GET", "/hackers/me", nil, function(me, me_err)
    if not me or not me.model then
      return hackerrank.report(me_err or "expired")
    end

    local user = vim.uri_encode(me.model.username, "rfc3986")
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
          if #failed > 0 then
            hackerrank.notify("Could not load: " .. table.concat(failed, ", "), vim.log.levels.WARN)
          end

          show(M.lines(data))
        end
      end)
    end
  end)
end

return M
