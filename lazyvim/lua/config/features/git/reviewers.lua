-- PR reviewers: repo collaborators and the multi-select picker.
local exec = require("config.utils.exec")
local pickers = require("config.utils.picker")
local cache = require("config.cache")
local notify_opts = require("config.features.git.context").notify_opts
local repo_gh = require("config.features.git.repo_gh")
local GH_TTL_MS = 5 * 60 * 60 * 1000 -- 5h

local M = {}

local repo_name = cache.resource({
  name = "gh.repo_name",
  label = "repo name",
  notify = notify_opts,
  ttl = GH_TTL_MS,
  repo = true,
  account = true,
  fetch = function(callback, root)
    exec.query({ "gh", "repo", "view", "--json", "nameWithOwner", "-q", ".nameWithOwner" }, { cwd = root }, callback)
  end,
})

local collaborators = repo_gh.resource({
  name = "gh.collaborators",
  label = "reviewers",
  ttl = GH_TTL_MS,
  fetch = function(callback, root)
    repo_name.get(function(repo)
      if not repo then
        callback(nil)
        return
      end

      local cmd = { "gh", "api", "repos/" .. repo .. "/collaborators", "--paginate", "--jq", ".[].login" }

      exec.query(cmd, { parse = "lines", cwd = root }, function(logins, err)
        if not logins then
          -- 403 = no push access; collaborators list unavailable, not an error
          if err:find("HTTP 403", 1, true) then
            callback({})
          else
            callback(nil, repo .. ": " .. err)
          end

          return
        end

        callback(logins)
      end)
    end, nil, root)
  end,
})

---@param root string the repo whose collaborators to offer
function M.select(title, callback, root)
  assert(root, "reviewers: no repo given")
  local function show_picker(logins)
    local items = vim.tbl_map(function(login)
      return { text = login }
    end, logins)

    pickers.menu_picker(items, function(selected)
      local reviewers = {}

      for _, sel in ipairs(selected) do
        table.insert(reviewers, sel.text)
      end

      callback(table.concat(reviewers, ","))
    end, {
      format = function(item, _)
        return { { item.text, "Function" } }
      end,
      title = { { title or "  Select reviewers ", "Function" } },
      width = 0.3,
      multi = true,
    })
  end

  collaborators.load(show_picker, nil, function()
    callback("")
  end, root)
end

M.collaborators = collaborators

return M
