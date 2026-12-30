package.path = "tests/?.lua;" .. package.path
local H = require("helpers")

local root = "/first"
local changes, edited, said, log_ok = {}, nil, {}, true

vim.notify = function(msg)
  said[#said + 1] = msg
end

package.loaded["config.cache"] = {
  root = function()
    return root
  end,
}
package.loaded["config.utils.picker"] = {}
package.loaded["config.features.git.branches"] = {}
package.loaded["config.utils.input"] = {
  HL = {},
  editor_input = function(_, lines)
    edited = lines
  end,
}
package.loaded["config.features.git.change"] = function(_, cmd, words)
  changes[#changes + 1] = { cmd, words.cwd }
end

H.processes(function(argv)
  if argv[2] == "branch" then
    root = "/second" -- Neovim moved while git was answering
    return "feature\n"
  end

  return log_ok and "title\n\nbody\n\n" or false
end)

local git = require("config.features.git.git")

H.test("a push stays in the repo whose branch was read", function()
  git.git_push()
  H.flush()
  H.eq({ { { "git", "push" }, "/first" } }, changes)
end)

H.test("amend prefills the whole message", function()
  git.git_commit(true)
  H.flush()
  H.eq({ "title", "", "body" }, edited)
end)

H.test("amend with no commit to read says so, and prefills nothing", function()
  edited, said, log_ok = nil, {}, false
  git.git_commit(true)
  H.flush()
  H.eq(nil, edited)
  assert(said[1] and said[1]:find("Failed to read", 1, true), vim.inspect(said))
end)

H.done()
