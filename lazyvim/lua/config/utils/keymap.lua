local M = {}

--- `opts.selection`: the key's Visual mapping acts on a preselect selection too, instead of dropping it.
function M.map(lhs, rhs, opts)
  if type(lhs) == "string" then
    lhs = { { lhs, rhs, opts } }
    opts = nil
  end

  local default_opts = opts or {}

  for _, item in ipairs(lhs) do
    if type(item) == "table" and #item >= 2 then
      local key = item[1]
      local command = item[2]
      local key_opts = vim.tbl_deep_extend("force", {}, default_opts, item[3] or {})
      local modes = key_opts.modes or { "n", "x" }
      key_opts.modes = nil

      local selection = key_opts.selection
      key_opts.selection = nil

      if type(modes) ~= "table" then
        modes = { modes }
      end

      if key_opts.noremap == nil then
        key_opts.noremap = true
      end

      if key_opts.silent == nil then
        key_opts.silent = true
      end

      if key_opts.expr == nil then
        key_opts.expr = false
      end

      if key_opts.desc == nil then
        key_opts.desc = type(command) == "string" and command or nil
      end

      vim.keymap.set(modes, key, command, key_opts)

      if selection then
        require("config.features.preselect").accept(key)
      end
    end
  end
end

function M.unmap(lhs, modes)
  if type(lhs) == "string" then
    lhs = { lhs }
  end

  local default_modes = modes or { "n" }

  if type(default_modes) ~= "table" then
    default_modes = { default_modes }
  end

  for _, item in ipairs(lhs) do
    if type(item) == "string" then
      pcall(vim.keymap.del, default_modes, item)
    elseif type(item) == "table" and #item >= 1 then
      local key = item[1]
      local key_modes = item[2] or default_modes

      if type(key_modes) ~= "table" then
        key_modes = { key_modes }
      end

      pcall(vim.keymap.del, key_modes, key)
    end
  end
end

-- "i" puts the keys ahead of whatever is waiting, such as the rest of a macro
function M.feed(keys, mode)
  vim.api.nvim_feedkeys(vim.keycode(keys), (mode or "n") .. "i", false)
end

-- the count typed before a key, to hand on to whatever the key runs
function M.typed_count()
  return vim.v.count > 0 and vim.v.count or ""
end

return M
