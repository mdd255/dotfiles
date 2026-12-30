package.path = "tests/?.lua;" .. package.path
local H = require("helpers")

local blame = true
local opts

package.loaded["gitsigns"] = {
  toggle_current_line_blame = function()
    blame = not blame
  end,
}
package.loaded["gitsigns.config"] = {
  config = setmetatable({}, {
    __index = function()
      return blame
    end,
  }),
}
package.loaded["diffview.actions"] = setmetatable({}, {
  __index = function()
    return function() end
  end,
})
package.loaded["diffview.lib"] = { get_current_view = function() end }
package.loaded["diffview"] = {
  setup = function(given)
    opts = given
  end,
}
package.loaded["config.utils.chrome"] = { bare_tab = function() end }
package.loaded["config.features.git"] = {}

require("config.features.git.diffview").setup()

H.test("line blame comes back after a second view was opened on top", function()
  opts.hooks.view_opened()
  vim.wait(300)
  opts.hooks.view_opened()
  vim.wait(300)
  H.eq(false, blame)

  opts.hooks.view_closed()
  H.eq(true, blame)
end)

H.done()
