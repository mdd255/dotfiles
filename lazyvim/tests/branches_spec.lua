package.path = "tests/?.lua;" .. package.path
local H = require("helpers")

local function git(dir, ...)
  local result = vim.system({ "git", "-C", dir, "-c", "user.name=t", "-c", "user.email=t@t", ... }):wait()
  assert(result.code == 0, result.stderr)
  return vim.trim(result.stdout)
end

local origin, clone = vim.fn.tempname(), vim.fn.tempname()
vim.fn.mkdir(origin, "p")
git(origin, "init", "-q", "-b", "main")
git(origin, "commit", "-q", "--allow-empty", "-m", "one")
git(origin, "branch", "both")
git(origin, "branch", "theirs")
assert(vim.system({ "git", "clone", "-q", origin, clone }):wait().code == 0)
git(clone, "branch", "-q", "both", "origin/both")
vim.cmd.cd(clone)

local listed
package.loaded["config.utils.picker"] = {
  menu_picker = function(items, on_select, opts)
    listed = { items = items, select = on_select, opts = opts }
  end,
}
package.loaded["config.features.git.account"] = { known_login = function() end }

local branches = require("config.features.git.branches")

local function pick(text)
  listed = nil
  local got

  branches.branch_picker({
    title = "t",
    on_confirm = function(ref, name)
      got = { ref, name }
    end,
  })
  vim.wait(2000, function()
    return listed ~= nil
  end)

  for _, item in ipairs(listed.items) do
    if item.text == text then
      listed.select(item)
    end
  end

  return got
end

H.test("a branch only origin has is listed and handed over as git can resolve it", function()
  H.eq({ "origin/theirs", "theirs" }, pick("origin/theirs"))
  git(clone, "rev-parse", "--verify", "origin/theirs")
end)

H.test("a local branch is preferred over its remote one", function()
  H.eq({ "both", "both" }, pick("both"))
  H.eq(nil, pick("origin/both"))
end)

H.test("get_branches still answers short names", function()
  local got

  branches.get_branches({ unique = true }, function(found)
    got = found
  end)
  vim.wait(2000, function()
    return got ~= nil
  end)
  table.sort(got)

  H.eq({ "both", "main", "theirs" }, got)
end)

H.test("the current branch is left out, though origin's copy is listed first", function()
  local out = "  remotes/origin/main\n* main\n  remotes/origin/x\n"

  H.eq({ "x" }, (branches.parse(out, true, true)))
end)

H.test("a branch whose name contains HEAD is listed, origin's HEAD pointer is not", function()
  local out = "* main\n  fix-HEADER\n  remotes/origin/HEAD -> origin/main\n"

  H.eq({ "main", "fix-HEADER" }, (branches.parse(out)))
end)

H.test("what git says instead of a branch name is not a branch", function()
  local out = "* (no branch, rebasing main)\n  (HEAD detached at 1a2b3c)\n  main\n"

  H.eq({ "main" }, (branches.parse(out)))
end)

H.done()
