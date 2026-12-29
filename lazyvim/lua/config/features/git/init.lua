-- Git and GitHub CLI operations, merged into a single namespace.
--   git.lua:       git command operations
--   gh.lua:        PR picker and PR actions
--   actions.lua:   GitHub Actions (required directly, not merged here)
--   account.lua, reviewers.lua, pr_create.lua: parts of the GitHub side
--   utils.lua, branches.lua, pr.lua, diffview.lua: helpers
-- "error" makes a name collision between the two modules fail loudly.
return vim.tbl_extend("error", require("config.features.git.git"), require("config.features.git.gh"))
