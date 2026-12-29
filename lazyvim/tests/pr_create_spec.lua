-- Run from lazyvim/: nvim --headless -u NONE -l tests/pr_create_spec.lua
package.path = "lua/?.lua;lua/?/init.lua;" .. package.path

local pr = require("config.features.git.pr")

local function same(a, b)
  assert(vim.deep_equal(a, b), vim.inspect(a) .. " ~= " .. vim.inspect(b))
end

-- base: origin's default branch, main when unknown, empty when it is the head itself
same(pr.default_base("origin/develop", "feat"), "develop")
same(pr.default_base("", "feat"), "main")
same(pr.default_base("origin/main", "main"), "")
same(pr.default_base("", "main"), "")

-- push unless origin already has the branch at the same commit
same(pr.needs_push("abc123", "abc123\trefs/heads/feat"), false)
same(pr.needs_push("abc123", "def456\trefs/heads/feat"), true)
same(pr.needs_push("abc123", ""), true)
same(pr.needs_push("", ""), true)

local data = { base = "main", target = "feat", title = "T t", body = "", assignee = "", reviewers = "", label = "" }
local bare = { "gh", "pr", "create", "--base", "main", "--head", "feat", "--title", "T t", "--body", "" }
same(pr.create_args(data), bare)

data.assignee, data.reviewers, data.label = "@me", "ann,bob", "bug"
same(
  pr.create_args(data),
  vim.list_extend(vim.deepcopy(bare), { "--assignee", "@me", "--reviewer", "ann,bob", "--label", "bug" })
)

print("pr_create_spec: ok")
