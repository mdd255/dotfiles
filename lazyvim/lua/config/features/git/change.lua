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

-- git has its own credentials: only what runs through gh depends on the gh account
local function gate(root, reads_github)
  return function(cmd, go, refused)
    if cmd[1] ~= "gh" then
      go()
    elseif reads_github then
      account.for_read(root, go)
    else
      account.for_write(root, go, refused)
    end
  end
end

--- One command per item. `words` are as for the shared change module's `each`, where `cwd` is `root`
--- unless stated, plus `reads_github`: a `gh` command is taken to change GitHub, and is refused under
--- another account, unless it says it only reads.
---@param kind "remote"|"runs"|"local"
---@param items any[]
---@param root string the repo whose data goes stale
function M.each(kind, items, words, root)
  local with = vim.tbl_extend("keep", words, { cwd = root })
  with.gate = gate(root, words.reads_github)

  core.each(kind, items, with, root)
end

--- The same for one command, described by its words.
---@param kind "remote"|"runs"|"local"
---@param cmd string[]
local function run(_, kind, cmd, words, root)
  local with = vim.tbl_extend("keep", words, { cwd = root })
  with.gate = gate(root, words.reads_github)

  core.run(kind, cmd, with, root)
end

return setmetatable(M, { __call = run })
