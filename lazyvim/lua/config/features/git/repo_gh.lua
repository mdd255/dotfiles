-- Cached GitHub data: read under the repo account, in the repo it was asked for.
local cache = require("config.cache")
local exec = require("config.utils.exec")
local account = require("config.features.git.account")
local notify_opts = require("config.features.git.context").notify_opts

local M = {}

--- A cached resource of a repo, read under its account.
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
  local R = { drop = inner.drop }

  function R.get(callback, variant, root)
    assert(root, spec.name .. ": no repo given")

    account.for_read(root, function()
      inner.get(callback, variant, root)
    end)
  end

  function R.load(callback, variant, on_fail, root)
    assert(root, spec.name .. ": no repo given")

    account.for_read(root, function()
      inner.load(callback, variant, on_fail, root)
    end)
  end

  --- Fetch ahead of being asked. Never switches: under another account it does nothing.
  function R.warm()
    local root = cache.root()

    account.when_matching(root, function()
      inner.get(function() end, nil, root)
    end)
  end

  return R
end

---@param args string[] what follows `gh`
---@param root string
---@param callback fun(data: table?, err?: string)
function M.json(args, root, callback)
  assert(root, "gh: no repo given")
  exec.query(vim.list_extend({ "gh" }, args), { cwd = root, parse = "json" }, callback)
end

return M
