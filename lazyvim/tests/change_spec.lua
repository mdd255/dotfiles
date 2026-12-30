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
-- what the account allows is repo_gh's business: record what it was asked
local allow
package.loaded["config.features.git.repo_gh"] = {
  under_account = function(argv, reads_only, root, action, on_refused)
    ran[#ran + 1] = (reads_only and "read " or "write ") .. argv[1] .. " " .. root
    allow(action, on_refused)
  end,
}
H.processes(function(argv, opts)
  ran[#ran + 1] = argv[1] .. " " .. tostring(opts.cwd)
  return ""
end)

local git_change = require("config.features.git.change")

local change = setmetatable({ stale = git_change.stale }, {
  __call = function(_, ...)
    git_change(...)
    H.flush()
  end,
})

local function reset()
  dropped, ran = {}, {}
  allow = function(action)
    action()
  end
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

H.test("a change writes to GitHub unless it says it only reads", function()
  reset()
  change("local", { "gh" }, { cwd = "/r", reads_github = true })
  H.eq({ "read gh /r", "gh /r" }, ran)
  H.eq({}, dropped)

  -- what it makes stale says nothing about GitHub
  reset()
  change("local", { "gh" }, { cwd = "/r" })
  H.eq("write gh /r", ran[1])
end)

H.test("a push from a subdirectory makes the repo's data stale", function()
  reset()
  local top = vim.fn.tempname()
  vim.fn.mkdir(top .. "/.git", "p")
  vim.fn.mkdir(top .. "/sub", "p")
  change("remote", { "git", "push" }, { cwd = top .. "/sub" })
  H.eq("git " .. top .. "/sub", ran[2])
  H.eq({ "prs " .. top, "runs " .. top }, dropped)
end)

H.test("a refused GitHub change runs nothing, drops nothing and tells the caller", function()
  reset()
  local failed = false
  allow = function(_, on_refused)
    on_refused()
  end
  change("remote", { "gh" }, {
    cwd = "/r",
    on_failure = function()
      failed = true
    end,
  })
  H.eq(true, failed)
  H.eq({ "write gh /r" }, ran)
  H.eq({}, dropped)
end)

H.test("a change stays in the repo it started in", function()
  reset()
  local later
  allow = function(action)
    later = action
  end
  change("remote", { "gh" }, {})
  local root = require("config.cache").root()
  vim.cmd.cd("/")
  later()
  H.flush()
  H.eq("gh " .. root, ran[#ran])
  H.eq({ "prs " .. root, "runs " .. root }, dropped)
end)

H.done()
