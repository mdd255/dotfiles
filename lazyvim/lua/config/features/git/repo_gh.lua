-- gh for this repo: data is read and changed under the repo account, in the repo it was asked for.
local cache = require("config.cache")
local exec = require("config.utils.exec")
local editor = require("config.utils.editor")
local account = require("config.features.git.account")
local notify_opts = require("config.features.git.context").notify_opts

local M = {}

--- A cached resource of the current repo, read under the repo account.
---@param spec table as for cache.resource; `repo`, `account` and `notify` are filled in.
--- Listed records get a `root` field: the repo to act on them in.
function M.resource(spec)
  local function fetch(callback, root, variant)
    spec.fetch(function(data, err)
      for _, record in ipairs(data or {}) do
        if type(record) == "table" then
          record.root = root
        end
      end

      callback(data, err)
    end, root, variant)
  end

  local defaults = { notify = notify_opts, repo = true, account = true }
  local inner = cache.resource(vim.tbl_extend("force", vim.tbl_extend("keep", spec, defaults), { fetch = fetch }))
  local R = { peek = inner.peek, drop = inner.drop }

  function R.get(callback, variant, root)
    root = root or cache.root()

    account.ensure_gh_account(function()
      inner.get(callback, variant, root)
    end, root)
  end

  function R.load(callback, variant, on_fail, root)
    root = root or cache.root()

    account.ensure_gh_account(function()
      inner.load(callback, variant, on_fail, root)
    end, root)
  end

  --- Fetch ahead of being asked. Never switches: under another account it does nothing.
  function R.warm()
    local root = cache.root()

    account.when_matching(function()
      inner.get(function() end, nil, root)
    end, root)
  end

  return R
end

-- Reading goes ahead under another account, after a warning. Changing GitHub is refused.

--- Run `action`, which changes GitHub, under the repo account.
---@param action fun()
---@param root? string
---@param on_refused? fun()
function M.ensure(action, root, on_refused)
  account.ensure_gh_account(action, root, on_refused or function() end)
end

--- Run `action`, which only reads GitHub, under the repo account.
---@param action fun()
---@param root? string
function M.read(action, root)
  account.ensure_gh_account(action, root)
end

--- Run `action`, which runs `argv` to make a change, under the credentials it needs. git has its
--- own: only what runs through gh depends on the gh account.
---@param argv string[]
---@param reads_only boolean whether it leaves GitHub as it was, as `gh pr checkout` does
---@param root string
---@param action fun()
---@param on_refused? fun()
function M.under_account(argv, reads_only, root, action, on_refused)
  if argv[1] ~= "gh" then
    action()
  elseif reads_only then
    M.read(action, root)
  else
    M.ensure(action, root, on_refused)
  end
end

---@param args string[] what follows `gh`
---@param root? string
---@param callback fun(data: table?, err?: string)
function M.json(args, root, callback)
  exec.query(vim.list_extend({ "gh" }, args), { cwd = root, parse = "json" }, callback)
end

---@param argv string[]
---@param root? string
---@param opts table as for exec.exec_async
function M.run(argv, root, opts)
  root = root or cache.root()

  M.read(function()
    exec.exec_async(argv, vim.tbl_extend("force", opts, { cwd = root }))
  end, root)
end

--- exec.query in the repo, under its account.
function M.query(argv, root, opts, callback)
  root = root or cache.root()

  M.read(function()
    exec.query(argv, vim.tbl_extend("force", opts, { cwd = root }), callback)
  end, root)
end

---@param argv string[]
---@param root? string
---@param opts? table as for editor.term_cmd
function M.terminal(argv, root, opts)
  root = root or cache.root()

  M.read(function()
    editor.term_cmd(argv, vim.tbl_extend("force", opts or {}, { cwd = root }))
  end, root)
end

return M
