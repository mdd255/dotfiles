package.path = "tests/?.lua;" .. package.path
local H = require("helpers")

local pr_view = require("config.features.git.pr")

local record = {
  number = 7,
  title = "T",
  author = { login = "ann" },
  isDraft = false,
  mergeStateStatus = "DIRTY",
  reviewDecision = "APPROVED",
}

local function texts(chunks)
  return table.concat(vim.tbl_map(function(c)
    return c[1]
  end, chunks))
end

H.test("a row shows number, title and author, coloured by state", function()
  local row = pr_view.row(record)

  assert(texts(row):find("7", 1, true) and texts(row):find("ann", 1, true), texts(row))
  H.eq("DiagnosticError", row[1][2])
  H.eq("DiagnosticOk", row[5][2])
end)

H.test("the action menu title counts unresolved threads", function()
  local title, hl = pr_view.title(record, 2)

  assert(title:find("#7", 1, true) and title:find("2 unresolved", 1, true), title)
  H.eq("DiagnosticError", hl)
end)

H.test("review threads that could not be read are unknown, not none", function()
  H.eq(nil, pr_view.unresolved_threads("not json"))
  H.eq(nil, pr_view.unresolved_threads('{"errors":[]}'))
  local title = pr_view.title(record, nil)
  assert(title:find("? unresolved", 1, true), title)
end)

H.test("a draft is muted", function()
  local _, hl = pr_view.title(vim.tbl_extend("force", record, { isDraft = true }), 0)

  H.eq("Comment", hl)
end)

H.test("a long comment is cut between characters", function()
  local items = pr_view.items({
    vim.tbl_extend("force", record, {
      labels = {},
      headRefName = "h",
      baseRefName = "b",
      additions = 1,
      deletions = 0,
      changedFiles = 1,
      comments = { { body = ("é"):rep(150) } },
    }),
  })
  local preview = items[1].preview.text

  assert(preview:find((" " .. ("é"):rep(99) .. "…"), 1, true), preview)
end)

H.done()
