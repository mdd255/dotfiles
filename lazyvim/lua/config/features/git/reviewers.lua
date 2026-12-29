-- PR reviewers: repo collaborators and the multi-select picker.
local utils = require("config.utils")
local custom_layout = utils.custom_layout
local cache = require("config.cache")
local snacks = require("snacks")
local shared = require("config.features.git.utils")
local notify_opts = shared.notify_opts
local GH_TTL_MS = shared.GH_TTL_MS

local M = {}

local repo_name = cache.resource({
  name = "gh.repo_name",
  ttl = GH_TTL_MS,
  repo = true,
  account = true,
  fetch = function(callback, root)
    utils.run(
      { "gh", "repo", "view", "--json", "nameWithOwner", "-q", ".nameWithOwner" },
      { cwd = root },
      function(result)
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
      end
    )
  end,
})

local collaborators = cache.resource({
  name = "gh.collaborators",
  ttl = GH_TTL_MS,
  repo = true,
  account = true,
  fetch = function(callback, root)
    repo_name.get(function(repo)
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
    end, nil, root)
  end,
})

function M.select(title, callback)
  if not collaborators.is_cached() then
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

  collaborators.get(show_picker)
end

M.collaborators = collaborators

return M
