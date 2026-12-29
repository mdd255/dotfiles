-- Run from lazyvim/: nvim --headless -u NONE -l tests/input_spec.lua
package.path = "lua/?.lua;lua/?/init.lua;" .. package.path

package.loaded["config.utils.layout"] = {
  flex_picker_size = function()
    return { width = 60 }
  end,
}

local input = require("config.utils.input")

local function press(lhs)
  vim.fn.maparg(lhs, "n", false, true).callback()
  vim.wait(50)
end

-- editor: cancel never reaches the accept callback
local got
input.editor_input(" Body ", { "keep me" }, function(body)
  got = body
end)
press("q")
assert(got == nil, "cancel must not call the callback")

input.editor_input(" Body ", { "subject", "", "body" }, function(body)
  got = body
end)
press("<C-CR>")
assert(got == "subject\n\nbody", "submit passes the whole text")

-- single line: cancel goes to on_cancel only
local accepted, cancelled = nil, 0
input.float_input(" Name ", {
  default = ".",
  on_cancel = function()
    cancelled = cancelled + 1
  end,
}, function(value)
  accepted = value
end)
press("<Esc>")
assert(accepted == nil, "Esc must not call the callback")
assert(cancelled == 1, "Esc calls on_cancel")

print("input_spec: ok")
