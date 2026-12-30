package.path = "tests/?.lua;" .. package.path
local H = require("helpers")
local kind = require("config.utils.field_kind")

H.test("each kind cleans its value its own way", function()
  H.eq("a b", kind.clean(nil, "  a b "))
  H.eq("a,b", kind.clean("list", " ,a, ,b, "))
  H.eq("  as typed ", kind.clean("text", "  as typed "))
end)

H.test("both item shapes read the same, and empty words are dropped", function()
  H.eq({ { word = "a" }, { word = "b", menu = "B" } }, kind.items({ "a", { word = "b", menu = "B" }, { word = "" } }))
end)

H.test("an item is named as written, else ignoring case", function()
  H.eq("Ab", kind.named({ "ab", "Ab" }, "Ab"))
  H.eq("ab", kind.named({ { word = "ab" } }, "AB"))
  H.eq(nil, kind.named({ "ab" }, "a"))
end)

H.test("only a choice has to be one of its items", function()
  H.eq(true, kind.strict(nil))
  H.eq(false, kind.strict("list"))
  H.eq(false, kind.strict("text"))
end)

H.done()
