-- Git and GitHub CLI operations, merged into a single namespace.
--   utils.lua: shared helpers (branch cache/picker, SSH passphrase, notify opts)
--   git.lua:   git command operations
--   gh.lua:    GitHub CLI operations
-- "error" makes a name collision between the two modules fail loudly.
return vim.tbl_extend("error", require("config.git-functions.git"), require("config.git-functions.gh"))
