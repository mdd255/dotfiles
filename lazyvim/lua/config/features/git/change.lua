-- Changes made from the git and GitHub pickers go through here: the kind says what each makes stale.
local cache = require("config.cache")
local mutation = require("config.utils.mutation")
local context = require("config.features.git.context")
local repo_gh = require("config.features.git.repo_gh")
local prs = require("config.features.git.prs")
local runs = require("config.features.git.runs")

-- "remote": what GitHub shows has changed, which also starts workflows. "runs": only workflow runs.
-- "local": only the checkout, the index, the tree or local history
local STALE = {
  remote = { prs, runs },
  runs = { runs },
  ["local"] = {},
}

local M = {}

local function stale_of(kind)
  return assert(STALE[kind], "unknown kind of change: " .. tostring(kind))
end

--- Forget what a change of this kind, already made, has made stale.
---@param kind "remote"|"runs"|"local"
---@param root? string
function M.stale(kind, root)
  for _, resource in ipairs(stale_of(kind)) do
    resource.drop(root)
  end
end

---@param kind "remote"|"runs"|"local"
---@param cmd string[]
---@param words table as for mutation.mutator, plus `after`: run on success, once nothing stale is left
local function run(_, kind, cmd, words)
  stale_of(kind)

  local root = words.cwd or cache.root()

  local function mutate(with)
    mutation.mutator(context.notify_opts, function()
      M.stale(kind, root)

      if words.after then
        words.after()
      end
    end)(cmd, with)
  end

  -- git has its own credentials: only what runs through gh depends on the gh account
  if cmd[1] ~= "gh" then
    mutate(words)
    return
  end

  local function mutate_in_repo()
    mutate(vim.tbl_extend("force", words, { cwd = root }))
  end

  -- a local gh command (`gh pr checkout`) only reads from GitHub: another account warns, not refuses
  local gate = kind == "local" and repo_gh.read or repo_gh.ensure
  gate(mutate_in_repo, root)
end

return setmetatable(M, { __call = run })
