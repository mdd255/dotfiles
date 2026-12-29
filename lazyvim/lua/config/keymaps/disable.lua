-- LazyVim and built-in default keymaps that are intentionally turned off.
local unmap = require("config.utils.keymap").unmap

unmap({
  { "j" },
  { "&" },
  { "<C-f>" },
  { "<C-b>" },
  { "<C-l>" },
  { "<Leader>up" },
  { "<Leader>uG" },
  { "gO" },
  { "gra" },
  { "gri" },
  { "grn" },
  { "grr" },
  { "grt" },
  { "grx" },
})

-- every mapping under these prefixes, so ones added by updates are dropped too
local prefixes = { vim.keycode("<Leader>b"), vim.keycode("<Leader>w") }

for _, mode in ipairs({ "n", "x" }) do
  for _, m in ipairs(vim.api.nvim_get_keymap(mode)) do
    local lhs = vim.keycode(m.lhs)

    for _, prefix in ipairs(prefixes) do
      if vim.startswith(lhs, prefix) then
        pcall(vim.keymap.del, mode, m.lhs)
      end
    end
  end
end

pcall(vim.keymap.del, "n", "gcc")

-- built-in commands, not mappings: they can only be shadowed
for _, lhs in ipairs({ "g'", "g`", "z=" }) do
  vim.keymap.set({ "n", "x" }, lhs, "<Nop>", { desc = "which_key_ignore" })
end
