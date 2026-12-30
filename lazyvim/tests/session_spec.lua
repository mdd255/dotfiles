package.path = "tests/?.lua;" .. package.path
local H = require("helpers")
local session = require("config.features.session")

local root = vim.fn.tempname()
vim.fn.mkdir(root .. "/in", "p")
vim.cmd.cd(root .. "/in")
local cwd = vim.uv.cwd()

local function loaded(path, modified)
  local buf = vim.fn.bufadd(path)
  vim.fn.bufload(buf)

  if modified then
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "unsaved" })
  end

  return buf
end

H.test("buffers outside the session's directory go, unless unsaved", function()
  local inside = loaded(cwd .. "/a")
  local outside = loaded(root .. "/b")
  local unsaved = loaded(root .. "/c", true)

  session.tidy()

  local valid = vim.api.nvim_buf_is_valid
  H.eq({ true, false, true }, { valid(inside), valid(outside), valid(unsaved) })
end)

H.test("tabs holding only blank buffers are closed, the last one is kept", function()
  vim.cmd.edit(cwd .. "/a")
  vim.cmd.tabnew()
  H.eq(2, #vim.api.nvim_list_tabpages())

  session.tidy()
  H.eq(1, #vim.api.nvim_list_tabpages())

  vim.cmd.enew()
  session.tidy()
  H.eq(1, #vim.api.nvim_list_tabpages())
end)

H.test("a terminal is not a file outside the directory: it stays", function()
  vim.cmd.enew()
  vim.fn.jobstart({ "sleep", "5" }, { term = true })
  local buf = vim.api.nvim_get_current_buf()
  vim.cmd.enew()

  session.tidy()

  H.eq(true, vim.api.nvim_buf_is_valid(buf))
  vim.api.nvim_buf_delete(buf, { force = true })
end)

H.test("only language servers rooted outside are stopped", function()
  local stopped = {}

  local function client(name, dir)
    return {
      root_dir = dir,
      stop = function()
        stopped[#stopped + 1] = name
      end,
    }
  end

  local get_clients = vim.lsp.get_clients
  vim.lsp.get_clients = function()
    return { client("here", cwd), client("below", cwd .. "/x"), client("away", root), client("none") }
  end

  session.tidy()
  vim.lsp.get_clients = get_clients

  H.eq({ "away" }, stopped)
end)

H.test("switching removes terminals before the session is loaded", function()
  vim.cmd.enew()
  vim.fn.jobstart({ "sleep", "5" }, { term = true })
  local buf = vim.api.nvim_get_current_buf()
  vim.cmd.enew()
  local alive

  session.switch(function()
    alive = vim.api.nvim_buf_is_valid(buf)
  end)

  H.eq(false, alive)
end)

H.test("a load is reported per buffer, and followed up once", function()
  local defer, later, warmed = vim.defer_fn, {}, 0
  vim.defer_fn = function(fn, ms)
    later[#later + 1] = { fn = fn, ms = ms }
  end
  local function warm()
    warmed = warmed + 1
  end

  session.loaded(warm)
  session.loaded(warm)
  H.eq({ 100, 10000 }, { later[1].ms, later[2].ms })
  H.eq(2, #later)

  later[1].fn()
  later[2].fn()
  H.eq(1, warmed)

  -- the next load is followed up again
  session.loaded(warm)
  H.eq(4, #later)
  vim.defer_fn = defer
end)

H.done()
