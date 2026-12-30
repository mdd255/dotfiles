package.path = "tests/?.lua;" .. package.path
local H = require("helpers")

local lists, reopened, actions, changed = {}, 0, nil, nil
local deps = { { name = "a", version = "1", spec = "1", description = "", is_dev = false } }

package.loaded["config.utils.picker"] = {
  resource_list = function(spec)
    lists[#lists + 1] = spec
    return function() end
  end,
  action_menu = function(_, ctx, handler)
    actions = function(key)
      handler(key, ctx)
    end
  end,
}
package.loaded["config.features.package-json.project"] = {
  notify_opts = {},
  current = function()
    return {
      manager = "npm",
      package = function()
        return {}
      end,
      dependencies = function()
        return vim.deepcopy(deps)
      end,
      change = function(_, action, names, after)
        changed = { action, names }
        after()
      end,
    }
  end,
}

require("config.features.package-json.packages").pick_packages()
local spec = lists[1]

H.test("packages are a resource list, read again on every load", function()
  local rows
  spec.source.load(nil, function(found)
    rows = found
  end)
  H.eq("a", spec.items(rows)[1].name)
  assert(spec.source.refresh, "no refresh key")
end)

H.test("a change to the packages reopens the list", function()
  spec.on_confirm({ { name = "a" } }, function()
    reopened = reopened + 1
  end)
  actions("update")
  H.eq({ "update", { "a" } }, changed)
  H.eq(1, reopened)
end)

H.test("no dependencies is a failed load, so nothing opens", function()
  local failed = false
  deps = {}
  spec.source.load(nil, error, function()
    failed = true
  end)
  H.eq(true, failed)
end)

H.done()
