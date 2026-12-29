-- Run from lazyvim/: nvim --headless -u NONE -l tests/history_spec.lua
package.path = "lua/?.lua;lua/?/init.lua;" .. package.path

local tmp = vim.fn.tempname()
vim.fn.mkdir(tmp, "p")
local stdpath = vim.fn.stdpath
vim.fn.stdpath = function(what)
  return what == "data" and tmp or stdpath(what)
end

local file = tmp .. "/pkgjson_args_history.json"
local history = require("config.features.package-json.history")

local function same(a, b)
  assert(vim.deep_equal(a, b), vim.inspect(a) .. " ~= " .. vim.inspect(b))
end

same({ history.last_run("/r") }, {})
same(history.script_order("/r"), {})
same(history.past_args("/r", "test"), {})

history.record("/r", "test", "--watch")
history.record("/r", "build", "")
same({ history.last_run("/r") }, { "build", "" })
same(history.script_order("/r"), { "build", "test" })
same(history.past_args("/r", "test"), { "--watch" })
same(history.past_args("/r", "build"), {})
same({ history.last_run("/other") }, {})

-- the file keeps its keys, so existing history still works
same(vim.json.decode(table.concat(vim.fn.readfile(file))), {
  ["/r|test"] = { "--watch" },
  ["/r|__script_order__"] = { "build", "test" },
  ["/r|__last_run__"] = { "build", "" },
})

-- history written before runs were recorded falls back to the script order
vim.fn.writefile({ vim.json.encode({ ["/o|__script_order__"] = { "lint" }, ["/o|lint"] = { "-q" } }) }, file)
same({ history.last_run("/o") }, { "lint", "-q" })

print("history_spec: ok")
