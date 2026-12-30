package.path = "tests/?.lua;" .. package.path
local H = require("helpers")
local item_source = require("config.utils.item_source")

--- A field whose items arrive when `answer` is called.
local function slow(depends)
  local pending = {}
  local field = {
    depends = depends,
    items = function(cb)
      pending[#pending + 1] = cb
    end,
  }

  local function answer(list, nth)
    pending[nth or #pending](list)
    H.flush()
  end

  return field, answer, pending
end

local function collector()
  local got = {}

  return got, function(list, failed)
    got[#got + 1] = { list, failed }
  end
end

H.test("everyone waiting is answered, the latest ask of each", function()
  local ask = item_source.new()
  local field, answer, pending = slow()
  local submit, on_submit = collector()
  local first, on_first = collector()
  local second, on_second = collector()

  ask(field, {}, on_submit, "submit")
  ask(field, {}, on_first, "complete")
  ask(field, {}, on_second, "complete")
  answer({ "a" })

  H.eq(1, #pending)
  H.eq({ { { "a" }, false } }, submit)
  H.eq({}, first)
  H.eq({ { { "a" }, false } }, second)
end)

H.test("a waiter outlives a change of what the field depends on", function()
  local ask = item_source.new()
  local field, answer = slow({ "k" })
  local submit, on_submit = collector()
  local complete, on_complete = collector()

  ask(field, { k = "1" }, on_submit, "submit")
  ask(field, { k = "2" }, on_complete, "complete")
  answer({ "old" }, 1)
  H.eq({}, submit)

  answer({ "new" }, 2)
  H.eq({ { { "new" }, false } }, submit)
  H.eq({ { { "new" }, false } }, complete)
end)

H.test("a failed load is not an empty list", function()
  local ask = item_source.new()
  local failed_field, fail = slow()
  local empty_field, answer = slow()
  local failed, on_failed = collector()
  local empty, on_empty = collector()

  ask(failed_field, {}, on_failed)
  fail(nil)
  ask(empty_field, {}, on_empty)
  answer({})

  H.eq({ { {}, true } }, failed)
  H.eq({ { {}, false } }, empty)
end)

H.test("a cached resource is a source that keeps failure apart from emptiness", function()
  local data
  local resource = {
    get = function(cb, variant, root)
      H.eq({ "v", "/r" }, { variant, root })
      cb(data)
    end,
  }
  local got = {}
  local source = item_source.cached(resource, function(found)
    return found.names
  end, "v", "/r")

  for _, answer in ipairs({ { names = { "a" } }, { names = {} }, false }) do
    data = answer or nil
    source(function(list)
      got[#got + 1] = list or "failed"
    end)
  end

  H.eq({ { "a" }, {}, "failed" }, got)
end)

H.done()
