package.path = "tests/?.lua;" .. package.path
local H = require("helpers")

local said = {}
vim.notify = function(message)
  said[#said + 1] = message
end

local git = require("config.features.git.git")

local function repo(subject)
  local dir = vim.fn.tempname()
  vim.fn.mkdir(dir .. "/sub", "p")
  vim.fn.writefile({ subject }, dir .. "/sub/f")

  for _, argv in ipairs({
    { "init", "-q" },
    { "add", "." },
    { "-c", "user.name=" .. subject, "-c", "user.email=t@t", "commit", "-qm", subject },
  }) do
    assert(vim.system(vim.list_extend({ "git", "-C", dir }, argv)):wait().code == 0)
  end

  return dir
end

H.test("blame reads the file's own repo, wherever Neovim is", function()
  local elsewhere, own, start = repo("elsewhere"), repo("own"), vim.fn.getcwd()
  vim.cmd.cd(elsewhere)
  vim.cmd.edit(own .. "/sub/f")

  git.git_blame()
  vim.wait(5000, function()
    return #said > 0
  end)
  vim.cmd.cd(start)

  H.eq(true, said[1]:find("(own", 1, true) ~= nil)
end)

H.done()
