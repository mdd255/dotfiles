-- Branch listing and the branch picker.
local exec = require("config.utils.exec")
local pickers = require("config.utils.picker")
local account = require("config.features.git.account")
local context = require("config.features.git.context")
local notify_opts = context.notify_opts

local M = {}

local function format_branch(item, current_branch)
  if current_branch and item.name == current_branch then
    return { { item.text, "DiagnosticOk" } }
  end

  local is_main = item.name == "main" or item.name == "master"
  return { { item.text, is_main and "DiagnosticWarn" or "Function" } }
end

--- Parse `git branch -a` output into short names and the set checked out in other worktrees.
---@return string[] branches, table<string, boolean> worktrees, table<string, boolean> remote_only on origin, not local
function M.parse(stdout, exclude_current, unique)
  local branches = {}
  local seen = {}
  -- found first: origin's copy of the current branch can be listed above it
  local current_branch = ("\n" .. stdout):match("\n%* ([^\r\n]+)")
  local worktree_set = {}
  local on_origin, is_local = {}, {}

  for line in stdout:gmatch("[^\r\n]+") do
    if line:match("^%+") then
      local wt = line:gsub("^%s*%+%s*", ""):gsub("^remotes/origin/", "")
      worktree_set[wt] = true
    end

    local ref = line:gsub("^%s*[%*%+]?%s*", "")
    local branch = ref:gsub("^remotes/origin/", "")

    if branch == ref then
      is_local[branch] = true
    else
      on_origin[branch] = true
    end

    local should_include = branch ~= ""
      -- "(HEAD detached at ..)" or "(no branch, ..)", and origin's "HEAD -> .." pointer
      and not branch:match("^%(")
      and not branch:match("^HEAD %->")
      and (not exclude_current or branch ~= current_branch)
      and (not unique or not seen[branch])

    if should_include then
      table.insert(branches, branch)

      if unique then
        seen[branch] = true
      end
    end
  end

  local remote_only = {}

  for branch in pairs(on_origin) do
    remote_only[branch] = not is_local[branch] or nil
  end

  return branches, worktree_set, remote_only
end

---@param opts { exclude_current?: boolean, unique?: boolean, local_only?: boolean, root: string }
---@param callback fun(branches: string[]?, worktrees?: table, remote_only?: table) nil when git failed
function M.get_branches(opts, callback)
  assert(opts.root, "branches: no repo given")
  local cmd = { "git", "branch", "--sort=-committerdate" }

  if not opts.local_only then
    table.insert(cmd, "-a")
  end

  local function parse(out)
    return { M.parse(out, opts.exclude_current, opts.unique) }
  end

  exec.query(cmd, { parse = parse, cwd = opts.root }, function(found, err)
    if not found then
      vim.notify("Failed to get branches: " .. err, vim.log.levels.ERROR, notify_opts)
      callback(nil)
      return
    end

    callback(found[1], found[2], found[3])
  end)
end

--- Local git only: nothing here waits on gh.
--- `opts.on_confirm(ref, name)`: `ref` is what git can resolve, shown as listed; `name` is the
--- short one, which `git checkout` turns into a local branch.
function M.branch_picker(opts)
  context.branch(function(current_branch)
    M.get_branches({
      exclude_current = opts.exclude_current,
      unique = true,
      local_only = opts.local_only,
      root = opts.root,
    }, function(branches, worktree_set, remote_only)
      if not branches then
        return
      end

      local items = {}

      for _, branch in ipairs(branches) do
        local ref = remote_only[branch] and ("origin/" .. branch) or branch

        table.insert(items, { text = ref, name = branch, _in_worktree = worktree_set[branch] })
      end

      local title = { { opts.title, opts.title_hl or "DiagnosticInfo" } }

      local login = account.known_login()

      if login and login ~= "" then
        table.insert(title, { "\u{00A0}(" .. login .. ")", "Comment" })
      end

      pickers.menu_picker(items, function(item)
        opts.on_confirm(item.text, item.name)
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
  end, opts.root)
end

return M
