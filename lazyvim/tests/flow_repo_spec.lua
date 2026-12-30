package.path = "tests/?.lua;" .. package.path
local H = require("helpers")

local calls, root = {}, "/a repo"

local function record(name)
  return function(...)
    calls[#calls + 1] = { name, ... }
  end
end

package.loaded["config.cache"] = {
  root = function()
    return root
  end,
}
package.loaded["config.features.git.branches"] = {}
package.loaded["config.features.git.context"] = {}
package.loaded["config.features.git.change"] = setmetatable({ stale = record("stale") }, {
  __call = function(_, ...)
    record("change")(...)
  end,
})
package.loaded["config.features.git.repo_gh"] = { run = record("run"), terminal = record("terminal") }
package.loaded["config.features.git.reviewers"] = { select = record("select"), collaborators = {} }

local repository = require("config.features.git.repo")

H.test("everything acts in the repo the flow was opened in", function()
  local repo = repository.open()
  root = "/elsewhere"
  calls = {}

  repo.change("remote", { "gh" }, { quiet = true })
  repo.run({ "gh" }, {})
  repo.terminal({ "gh" })
  repo.pick_reviewers("T", print)

  H.eq({ "change", "remote", { "gh" }, { quiet = true }, "/a repo" }, calls[1])
  H.eq({ "run", { "gh" }, "/a repo", {} }, calls[2])
  H.eq({ "terminal", { "gh" }, "/a repo" }, calls[3])
  H.eq({ "select", "T", print, "/a repo" }, calls[4])
end)

H.test("git runs where the flow was started, and what goes stale is its repo's", function()
  calls = {}
  repository.at("/a repo", "/a repo/sub").change("local", { "git" }, {})

  H.eq({ "change", "local", { "git" }, { cwd = "/a repo/sub" }, "/a repo" }, calls[1])
end)

H.test("a diff is of the flow repo, wherever Neovim is", function()
  local ran
  local cmd = vim.cmd
  vim.cmd = function(c)
    ran = c
  end
  repository.at("/a repo").diff("main...HEAD")
  vim.cmd = cmd

  H.eq("DiffviewOpen -C/a\\ repo main...HEAD", ran)
end)

H.done()
