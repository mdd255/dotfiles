-- The repo a git or GitHub flow was opened in: what the flow reads and changes is there, wherever Neovim
-- is by then.
local cache = require("config.cache")
local exec = require("config.utils.exec")
local editor = require("config.utils.editor")
local account = require("config.features.git.account")
local branches = require("config.features.git.branches")
local change = require("config.features.git.change")
local context = require("config.features.git.context")
local item_source = require("config.utils.item_source")
local reviewers = require("config.features.git.reviewers")

local M = {}

--- Bind to the repo Neovim is in now.
function M.open()
  return M.at(cache.root())
end

--- The same, with git run from the directory Neovim is in, so that `.` means what is under it.
function M.here()
  return M.at(cache.root(), vim.fn.getcwd())
end

--- Bind to the repo at `root`, such as the one a listed record came from.
---@param root string
---@param dir? string where git runs, `root` unless stated
function M.at(root, dir)
  dir = dir or root

  local R = { root = root }

  --- exec.query in the repo, under git's own credentials.
  function R.query(argv, callback, opts)
    exec.query(argv, vim.tbl_extend("force", opts or {}, { cwd = dir }), callback)
  end

  ---@param callback fun(branch: string) "" on a detached HEAD
  function R.head(callback)
    context.branch(callback, root)
  end

  --- branches.branch_picker over the repo's branches.
  function R.branch_picker(opts)
    branches.branch_picker(vim.tbl_extend("force", opts, { root = root }))
  end

  ---@param callback fun(names: string[]?) local and origin's, each once; nil when git failed
  function R.branches(callback)
    branches.get_branches({ unique = true, root = root }, callback)
  end

  --- Item source of who can review.
  R.collaborators = item_source.cached(reviewers.collaborators, nil, nil, root)

  --- Pick reviewers; `callback` gets them comma separated, "" for none.
  function R.pick_reviewers(title, callback)
    reviewers.select(title, callback, root)
  end

  --- A change from a picker: `kind` says what it makes stale, see change.lua.
  function R.change(kind, cmd, words)
    -- git runs where the flow was started, `gh` at the top of the repo
    change(kind, cmd, vim.tbl_extend("error", words, { cwd = cmd[1] == "git" and dir or nil }), root)
  end

  --- The same for one command per item, described as for the git change module's `each`.
  function R.each(kind, items, words)
    local function cwd(cmd)
      return cmd[1] == "git" and dir or root
    end

    change.each(kind, items, vim.tbl_extend("error", words, { cwd = cwd }), root)
  end

  --- Run a gh command that reads, under the repo account.
  ---@param argv string[]
  ---@param opts table as for exec.exec_async
  function R.run(argv, opts)
    account.for_read(root, function()
      exec.exec_async(argv, vim.tbl_extend("force", opts, { cwd = root }))
    end)
  end

  --- The same, in a terminal.
  ---@param argv string[]
  ---@param opts? table as for editor.term_cmd
  function R.terminal(argv, opts)
    account.for_read(root, function()
      editor.term_cmd(argv, vim.tbl_extend("force", opts or {}, { cwd = root }))
    end)
  end

  --- The same, as exec.query.
  function R.gh_query(argv, opts, callback)
    account.for_read(root, function()
      exec.query(argv, vim.tbl_extend("force", opts, { cwd = root }), callback)
    end)
  end

  function R.diff(range)
    vim.cmd("DiffviewOpen -C" .. vim.fn.fnameescape(root) .. " " .. range)
  end

  --- Switch to the repo account, then run `callback`. It runs anyway, after a warning, when that
  --- account cannot be used.
  ---@param callback fun()
  function R.use_account(callback)
    account.for_read(root, callback)
  end

  --- Run `action`, which changes GitHub, under the repo account. It is refused under another one.
  ---@param action fun()
  ---@param on_refused? fun()
  function R.ensure(action, on_refused)
    account.for_write(root, action, on_refused)
  end

  return R
end

return M
