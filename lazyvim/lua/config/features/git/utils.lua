-- Shared helpers for the git feature: notify options and branch listing/picker.
local exec = require("config.utils.exec")
local pickers = require("config.utils.picker")
local context = require("config.features.git.context")
local branch_logic = require("config.features.git.branches")

local M = {}

local function format_branch(item, current_branch)
  if current_branch and item.text == current_branch then
    return { { item.text, "DiagnosticOk" } }
  end

  local is_main = item.text == "main" or item.text == "master"
  return { { item.text, is_main and "DiagnosticWarn" or "Function" } }
end

local notify_opts = { title = " Git" }

local GH_TTL_MS = 5 * 60 * 60 * 1000
local function get_branches(exclude_current, unique, local_only)
  return function(callback)
    local cmd = { "git", "branch", "--sort=-committerdate" }

    if not local_only then
      table.insert(cmd, "-a")
    end

    exec.run(cmd, {}, function(result)
      if result.code ~= 0 then
        vim.notify("Failed to get branches", vim.log.levels.ERROR, notify_opts)
        callback(nil)
        return
      end

      callback(branch_logic.parse(result.stdout, exclude_current, unique))
    end)
  end
end

local function branch_picker(opts)
  -- required here: account.lua requires this module
  local fetch_current_login = require("config.features.git.account").fetch_current_login
  context.branch(function(current_branch)
    fetch_current_login(function(current_login)
      get_branches(opts.exclude_current, true, opts.local_only)(function(branches, worktree_set)
        if not branches then
          return
        end

        local items = {}

        for _, branch in ipairs(branches) do
          table.insert(items, { text = branch, _in_worktree = worktree_set and worktree_set[branch] })
        end

        local title = { { opts.title, opts.title_hl or "DiagnosticInfo" } }

        if current_login and current_login ~= "" then
          table.insert(title, { "\u{00A0}(" .. current_login .. ")", "Comment" })
        end

        pickers.menu_picker(items, function(item)
          opts.on_confirm(item.text)
        end, {
          title = title,
          width = 0.55,
          format = function(item, _)
            if opts.format then
              return opts.format(item, current_branch)
            end

            local chunks = format_branch(item, current_branch)

            if item._in_worktree then
              table.insert(chunks, { "  worktree", "Comment" })
            end

            return chunks
          end,
        })
      end)
    end)
  end)
end

M.notify_opts = notify_opts
M.GH_TTL_MS = GH_TTL_MS
M.get_branches = get_branches
M.branch_picker = branch_picker

return M
