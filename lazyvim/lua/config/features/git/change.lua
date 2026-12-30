-- Changes made from the git and GitHub pickers go through here: the kind says what each makes stale.
local changes = require("config.utils.change")
local context = require("config.features.git.context")
local account = require("config.features.git.account")
local prs = require("config.features.git.pr_data")
local runs = require("config.features.git.run_data")

-- "remote": what GitHub shows has changed, which also starts workflows. "runs": only workflow runs.
-- "local": only the checkout, the index, the tree or local history
local core = changes.new(context.notify_opts, {
  remote = { prs, runs },
  runs = { runs },
  ["local"] = {},
})

local M = {
  --- Forget what a change of this kind, already made, has made stale.
  ---@type fun(kind: "remote"|"runs"|"local", root?: string)
  stale = core.stale,
}

---@param kind "remote"|"runs"|"local"
---@param cmd string[]
---@param words table as for the shared change module's `run`, where `cwd` is `root` unless stated, plus `reads_github`: a `gh` command
--- is taken to change GitHub, and is refused under another account, unless it says it only reads
---@param root string the repo whose data goes stale
local function run(_, kind, cmd, words, root)
  core.check(kind)

  local with = vim.tbl_extend("keep", words, { cwd = root })

  local function go()
    core.run(kind, cmd, with, root)
  end

  -- git has its own credentials: only what runs through gh depends on the gh account
  if cmd[1] ~= "gh" then
    go()
  elseif words.reads_github then
    account.for_read(root, go)
  else
    account.for_write(root, go, words.on_failure)
  end
end

return setmetatable(M, { __call = run })
