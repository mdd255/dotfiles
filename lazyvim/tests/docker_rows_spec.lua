package.path = "tests/?.lua;" .. package.path
local H = require("helpers")
local container = require("config.features.docker.container")
local image = require("config.features.docker.image")

H.test("a container row has its ports and size shortened, and leaves the record alone", function()
  local record = {
    ID = "c1",
    Names = "web",
    Image = "nginx",
    Size = "2B (virtual 9MB)",
    Status = "Up",
    State = "running",
    Ports = "0.0.0.0:80->80/tcp, :::80->80/tcp",
    RunningFor = "1h",
    CreatedAt = "today",
  }
  local before = vim.deepcopy(record)
  local item = container.item(record)

  H.eq({ "80/tcp", "2B" }, { item.Ports, item.Size })
  H.eq(before, record)
  assert(item.preview.text:find("Ports:       80/tcp", 1, true), item.preview.text)
  H.eq("DiagnosticOk", container.format(item)[1][2])
end)

H.test("an image row fills in what is missing, and leaves the record alone", function()
  local record = { ID = "i1", CreatedSince = "1h", CreatedAt = "today" }
  local item = image.item(record)

  H.eq({ "N/A", "N/A", "N/A" }, { item.Repository, item.Tag, item.Size })
  H.eq({ ID = "i1", CreatedSince = "1h", CreatedAt = "today" }, record)
end)

H.test("an image is named by repository and tag, or by id when it has none", function()
  -- "repo:latest" would be another image, or none
  H.eq("i1", image.ref({ ID = "i1", Repository = "me/app", Tag = "<none>" }))
  H.eq("i1", image.ref({ ID = "i1", Repository = "<none>" }))
  local item = image.item({ ID = "i1", Repository = "me/app", Tag = "v1", CreatedSince = "1h", CreatedAt = "t" })
  H.eq("app:v1", vim.trim(image.format(item)[1][1]))
end)

H.done()
