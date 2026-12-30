package.path = "tests/?.lua;" .. package.path
local H = require("helpers")
local text = require("config.utils.text")

H.test("a name that fits is kept", function()
  H.eq("né", text.tail("né", 2))
end)

H.test("a long name keeps its end, cut between characters", function()
  H.eq("…éé", text.tail("ééééé", 3))
  H.eq("…本", text.tail("日本日本", 4))
end)

H.test("no columns, no text", function()
  H.eq("", text.tail("abc", 0))
  H.eq("", text.tail("abc", -1))
end)

H.test("a long text keeps its start, cut between characters", function()
  H.eq("né", text.head("né", 2))
  H.eq("éé…", text.head("ééééé", 3))
  H.eq("日…", text.head("日本日本", 4))
  H.eq("", text.head("abc", 0))
end)

H.test("fit fills exactly the width", function()
  H.eq("né  ", text.fit("né", 4))
  H.eq("éé…", text.fit("ééééé", 3))
  H.eq("日… ", text.fit("日本日本", 4))
  H.eq("", text.fit("abc", 0))
end)

H.done()
