-- Changes made from the git and GitHub pickers go through here: the kind says what each makes stale.
local cache = require("config.cache")
local changes = require("config.utils.change")
local context = require("config.features.git.context")
local repo_gh = require("config.features.git.repo_gh")
local prs = require("config.features.git.prs")
local runs = require("config.features.git.runs")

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
---@param words table as for the shared change module's `run`
local function run(_, kind, cmd, words)
  core.check(kind)

  -- lists are cached by the top of the repo, and a command may run below it
  local root = words.cwd and (vim.fs.root(words.cwd, ".git") or words.cwd) or cache.root()

  -- git has its own credentials: only what runs through gh depends on the gh account
  if cmd[1] ~= "gh" then
    core.run(kind, cmd, words, root)
    return
  end

  local function run_in_repo()
    core.run(kind, cmd, vim.tbl_extend("keep", words, { cwd = root }), root)
  end

  -- a local gh command (`gh pr checkout`) only reads from GitHub: another account warns, not refuses
  if kind == "local" then
    repo_gh.read(run_in_repo, root)
  else
    repo_gh.ensure(run_in_repo, root, words.on_failure)
  end
end

return setmetatable(M, { __call = run })
