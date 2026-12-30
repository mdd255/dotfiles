package.path = "tests/?.lua;" .. package.path
local H = require("helpers")

local exec = require("config.utils.exec")

local answer
H.processes(function()
  if type(answer) == "function" then
    answer()
  end

  return answer
end)

local function query(response, opts)
  answer = response
  local value, err, called

  exec.query({ "tool" }, opts, function(...)
    value, err = ...
    called = true
  end)
  H.flush()
  assert(called, "never answered")

  return value, err
end

H.test("text is trimmed", function()
  H.eq("main", (query("main\n", {})))
end)

H.test("lines keep their indentation, and no output is no lines", function()
  H.eq({ "  a", "b" }, (query("  a\n\nb\n", { parse = "lines" })))
  H.eq({}, (query("", { parse = "lines" })))
end)

H.test("json is decoded", function()
  H.eq({ 1 }, (query("[1]", { parse = "json" })))
end)

H.test("a parse function gets the raw output", function()
  H.eq(3, (query("a\n\n", { parse = string.len })))
end)

H.test("a failed command gives no value, and says why", function()
  H.eq({ nil, "boom" }, { query(false, {}) })
  H.eq({ nil, "exit 2" }, { query({ code = 2 }, {}) })
end)

H.test("a command that cannot start is a failure too", function()
  local value, err = query(function()
    error("ENOENT")
  end, {})

  H.eq(nil, value)
  assert(err:find("ENOENT"), err)
end)

H.test("output that cannot be parsed is a failure", function()
  for _, parse in ipairs({
    "json",
    function()
      error("bad")
    end,
    function() end,
  }) do
    local value, err = query("not json", { parse = parse })

    H.eq(nil, value)
    assert(err and err ~= "", "no reason given")
  end
end)

H.test("JSON null reads as nil", function()
  H.processes(function()
    return '[{"conclusion":null}]'
  end)
  local got

  require("config.utils.exec").query({ "x" }, { parse = "json" }, function(value)
    got = value
  end)
  H.flush()

  H.eq(nil, got[1].conclusion)
end)

H.test("each filter is described once", function()
  H.eq(
    { "status", "skills", "difficulty", "subdomains" },
    vim.tbl_map(function(f)
      return f.name
    end, require("config.features.hackerrank.query").FILTERS)
  )
end)

H.done()
