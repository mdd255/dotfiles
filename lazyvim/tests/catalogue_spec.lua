package.path = "tests/?.lua;" .. package.path
local H = require("helpers")

vim.env.XDG_DATA_HOME = vim.fn.tempname()

package.loaded["config.features.hackerrank.api"] = {}
package.loaded["config.features.hackerrank"] = {}

local catalogue = require("config.features.hackerrank.catalogue")

H.test("changing the track keeps the filters every track has", function()
  catalogue.set_filters({ status = { "solved" }, subdomains = { "warmup" }, skills = { "x" } })
  catalogue.set_track("sql")

  H.eq({ track = "sql", filters = { status = { "solved" }, subdomains = {}, skills = {} } }, catalogue.state())
end)

H.test("a skill replaces the one before, and none clears it", function()
  catalogue.set_skill("a")
  H.eq({ "a" }, catalogue.state().filters.skills)

  catalogue.set_skill(false)
  H.eq({}, catalogue.state().filters.skills)
end)

H.done()
