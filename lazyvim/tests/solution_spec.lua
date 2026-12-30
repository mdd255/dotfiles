package.path = "tests/?.lua;" .. package.path
local H = require("helpers")
local hackerrank = require("config.features.hackerrank")
local solution = require("config.features.hackerrank.solution")

local function fresh()
  hackerrank.config.root = vim.uv.fs_realpath(vim.fn.fnamemodify(vim.fn.tempname(), ":h")) .. "/hr" .. vim.uv.hrtime()
end

local MODEL = {
  slug = "sum",
  typescript_template_head = "// head\r\n",
  typescript_template = "solve();\n",
  typescript_template_tail = "// tail",
}

local function edit(path)
  vim.cmd.edit({ path, bang = true })
  return vim.api.nvim_get_current_buf()
end

H.test("a new solution reads back as what would be submitted, edits saved", function()
  fresh()
  local buf = edit(solution.ensure("algorithms", MODEL, "typescript"))

  H.eq({ track = "algorithms", slug = "sum", lang = "typescript" }, solution.of(buf))
  vim.api.nvim_buf_set_lines(buf, 2, 3, false, { "answer();" })

  local request = solution.read(buf)

  H.eq({ slug = "sum", lang = "typescript", code = "// head\nanswer();\n// tail\n" }, request)
  H.eq(false, vim.bo[buf].modified)
end)

H.test("ensuring again leaves the file as it is", function()
  fresh()
  local path = solution.ensure("algorithms", MODEL, "typescript")
  vim.fn.writefile({ "mine" }, path)

  H.eq(path, solution.ensure("algorithms", MODEL, "typescript"))
  H.eq({ "mine" }, vim.fn.readfile(path))
end)

H.test("work saved under the old name moves to the new one", function()
  fresh()
  local dir = hackerrank.config.root .. "/algorithms/sum"
  vim.fn.mkdir(dir, "p")
  vim.fn.writefile({ "old work" }, dir .. "/solution.ts")

  H.eq({ "old work" }, vim.fn.readfile(solution.ensure("algorithms", MODEL, "typescript")))
  H.eq(nil, vim.uv.fs_stat(dir .. "/solution.ts"))
end)

H.test("a buffer without exactly one pair of markers is not sent", function()
  fresh()
  local buf = edit(solution.ensure("algorithms", MODEL, "typescript"))

  for _, lines in ipairs({ { "code" }, { "// hr:begin", "// hr:begin", "// hr:end" }, { "// hr:end", "// hr:begin" } }) do
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    local request, err = solution.read(buf)
    H.eq(nil, request)
    H.eq(true, err:find("hr:begin", 1, true) ~= nil)
  end
end)

H.test("another buffer is not a solution", function()
  fresh()
  local buf = edit(vim.fn.tempname())

  H.eq(nil, solution.of(buf))
  H.eq(nil, (solution.read(buf)))
end)

H.done()
