local find_pkg_root = require("config.features.package-json.project").find_pkg_root
local packages = require("config.features.package-json.packages")
local scripts = require("config.features.package-json.scripts")
local script_run = require("config.features.package-json.script_run")

local M = {}

M.pick_packages = packages.pick_packages
M.pick_scripts = scripts.pick_scripts
M.rerun_last = scripts.rerun_last
M.toggle_output = script_run.toggle_output

-- ── Setup ─────────────────────────────────────────────────────────────────────

--- Set buffer-local npm keymaps on `buf` if its file sits under a package.json.
--- Called from the FileType autocmd in config/autocmds.lua.
---@param buf integer
function M.attach(buf)
  if not find_pkg_root(buf) then
    return
  end

  local opts = { buffer = buf, silent = true }
  vim.keymap.set("n", "<Leader>pp", M.pick_packages, vim.tbl_extend("force", opts, { desc = "npm: packages" }))
  vim.keymap.set("n", "<Leader>ps", M.pick_scripts, vim.tbl_extend("force", opts, { desc = "npm: scripts" }))
  vim.keymap.set("n", "<Leader>po", M.rerun_last, vim.tbl_extend("force", opts, { desc = "npm: rerun last" }))
  vim.keymap.set("n", "<Leader>pl", M.toggle_output, vim.tbl_extend("force", opts, { desc = "npm: toggle output" }))
end

return M
