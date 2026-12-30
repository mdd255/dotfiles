package.path = "tests/?.lua;" .. package.path
local H = require("helpers")

local dropped, ran

local function cached(name)
  return {
    drop = function(root)
      dropped[#dropped + 1] = name .. " " .. tostring(root)
    end,
  }
end

package.loaded["config.features.git.prs"] = cached("prs")
package.loaded["config.features.git.runs"] = cached("runs")
package.loaded["config.features.git.context"] = { notify_opts = {} }
package.loaded["config.features.git.repo_gh"] = {
  ensure = function(action, root)
    ran[#ran + 1] = "ensure " .. root
    action()
  end,
  read = function(action, root)
    ran[#ran + 1] = "account " .. root
    action()
  end,
}
package.loaded["config.utils.mutation"] = {
  mutator = function(_, changed)
    return function(cmd, words)
      ran[#ran + 1] = cmd[1] .. " " .. tostring(words.cwd)
      changed()
    end
  end,
}

local change = require("config.features.git.change")

local function reset()
  dropped, ran = {}, {}
end

H.test("a remote change makes PRs and runs stale", function()
  reset()
  change("remote", { "gh" }, { cwd = "/r" })
  H.eq({ "prs /r", "runs /r" }, dropped)
end)

H.test("a run change makes only runs stale", function()
  reset()
  change("runs", { "gh" }, { cwd = "/r" })
  H.eq({ "runs /r" }, dropped)
end)

H.test("staleness can be stated for a command run elsewhere", function()
  reset()
  change.stale("remote", "/form")
  H.eq({ "prs /form", "runs /form" }, dropped)
end)

H.test("a local gh command runs under the repo account, in its repo", function()
  reset()
  change("local", { "gh" }, { cwd = "/r" })
  H.eq({ "account /r", "gh /r" }, ran)
  H.eq({}, dropped)
end)

H.test("a local git command needs no account", function()
  reset()
  change("local", { "git" }, {})
  H.eq({ "git nil" }, ran)
end)

H.test("a git push needs no gh account, and still makes GitHub data stale", function()
  reset()
  package.loaded["config.features.git.repo_gh"].ensure = error
  change("remote", { "git", "push" }, { cwd = "/r" })
  H.eq({ "git /r" }, ran)
  H.eq({ "prs /r", "runs /r" }, dropped)
end)

H.test("a GitHub change is refused with the account: nothing runs, nothing is dropped", function()
  reset()
  package.loaded["config.features.git.repo_gh"].ensure = function() end
  change("remote", { "gh" }, { cwd = "/r" })
  H.eq({}, ran)
  H.eq({}, dropped)
end)

H.test("a push from a subdirectory makes the repo's data stale", function()
  reset()
  local top = vim.fn.tempname()
  vim.fn.mkdir(top .. "/.git", "p")
  vim.fn.mkdir(top .. "/sub", "p")
  change("remote", { "git", "push" }, { cwd = top .. "/sub" })
  H.eq({ "git " .. top .. "/sub" }, ran)
  H.eq({ "prs " .. top, "runs " .. top }, dropped)
end)

H.test("a refused GitHub change tells the caller it failed", function()
  reset()
  local failed = false
  package.loaded["config.features.git.repo_gh"].ensure = function(_, _, on_refused)
    on_refused()
  end
  change("remote", { "gh" }, {
    cwd = "/r",
    on_failure = function()
      failed = true
    end,
  })
  H.eq(true, failed)
end)

H.test("a GitHub change stays in the repo it started in", function()
  reset()
  local later
  package.loaded["config.features.git.repo_gh"].ensure = function(action)
    later = action
  end
  change("remote", { "gh" }, {})
  local root = require("config.cache").root()
  vim.cmd.cd("/")
  later()
  H.eq({ "gh " .. root }, ran)
  H.eq({ "prs " .. root, "runs " .. root }, dropped)
end)

H.done()
