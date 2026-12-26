-- Shared helpers, split by concern and re-exported as a single namespace.
--   layout.lua: snacks layout + picker sizing
--   input.lua:  highlight palette, floating input, confirm prompt
--   editor.lua: cursor motions, macros, terminal
--   keymap.lua: map/unmap helpers
--   picker.lua: menu picker, picker selection, cached resource picker
--   exec.lua:   async process helpers, notify opts
--   form.lua:   multi-field form UI
--   text.lua:   buffer positions, line matches, reading a typed character
local parts = { "layout", "input", "editor", "keymap", "picker", "exec", "form", "text" }

local M = {}

for _, name in ipairs(parts) do
  for key, value in pairs(require("config.utils." .. name)) do
    assert(M[key] == nil, ("config.utils: duplicate export '%s' in %s"):format(key, name))
    M[key] = value
  end
end

return M
