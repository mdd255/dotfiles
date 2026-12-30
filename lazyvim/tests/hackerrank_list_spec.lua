package.path = "tests/?.lua;" .. package.path
local H = require("helpers")

local specs, opened = {}, 0
local track = "algorithms"

package.loaded["config.features.hackerrank.catalogue"] = {
  state = function()
    return { track = track, filters = {} }
  end,
  load = function(state, cb)
    cb(state.filters, { state.track })
  end,
}
package.loaded["config.features.hackerrank"] = {}
package.loaded["config.features.hackerrank.query"] = { FILTERS = {} }
package.loaded["config.utils.picker"] = {
  resource_list = function(spec)
    specs[#specs + 1] = spec

    return function()
      opened = opened + 1
    end
  end,
}

local list = require("config.features.hackerrank.list")

H.test("the problem list is one resource list, opened again and again", function()
  list.open()
  list.open()

  H.eq({ 1, 2 }, { #specs, opened })
end)

H.test("each load reads the saved state", function()
  local data

  track = "sql"
  specs[1].source.load(nil, function(found)
    data = found
  end)

  H.eq({ "sql" }, data.problems)
  H.eq("sql · 1", specs[1].title(data))
end)

H.done()
