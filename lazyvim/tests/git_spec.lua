package.path = "tests/?.lua;" .. package.path
local H = require("helpers")

local root = "/first"
local changes, ran, said, log_ok = {}, {}, {}, true
local picked, typed, edited, opened
local stashes

-- Neovim sits below the top of its repo
vim.fn.getcwd = function()
  return root .. "/sub"
end

vim.notify = function(msg)
  said[#said + 1] = msg
end

vim.api.nvim_create_user_command("DiffviewClose", function() end, {})
vim.api.nvim_create_user_command("DiffviewOpen", function(o)
  opened = o.args
end, { nargs = "*" })

package.loaded["config.cache"] = {
  root = function()
    return root
  end,
}
package.loaded["config.utils.picker"] = {
  menu_picker = function(items, on_select)
    picked = { items = items, select = on_select }
  end,
  action_menu = function(actions, item)
    picked = { actions = actions, item = item }
  end,
}
package.loaded["config.features.git.branches"] = {
  branch_picker = function(opts)
    picked = { root = opts.root, select = opts.on_confirm }
  end,
}
package.loaded["config.utils.input"] = {
  HL = {},
  custom_input = function(_, _, reply)
    typed = reply
  end,
  editor_input = function(_, lines, reply)
    edited, typed = lines, reply
  end,
}
package.loaded["config.features.git.change"] = function(_, cmd, words)
  changes[#changes + 1] = { cmd = table.concat(cmd, " "), cwd = words.cwd, after = words.after }
end
package.loaded["config.features.git.repo_gh"] = {}
package.loaded["config.features.git.reviewers"] = { collaborators = function() end }

H.processes(function(argv, opts)
  ran[#ran + 1] = { argv[2], opts.cwd }

  if argv[2] == "branch" then
    return "feature\n"
  elseif argv[2] == "stash" then
    return stashes
  elseif argv[2] == "log" and argv[3] == "--oneline" then
    return "abc123 one\n"
  end

  return log_ok and "title\n\nbody\n\n" or false
end)

local git = require("config.features.git.git")

local function reset()
  root, changes, ran, said, log_ok = "/first", {}, {}, {}, true
  picked, typed, edited, opened = nil, nil, nil, nil
  stashes = "h1 stash@{0}: WIP\n"
end

--- Neovim moves to another repo while a picker or a prompt is open.
local function move()
  H.flush()
  root = "/second"
end

local function changed()
  return vim.tbl_map(function(c)
    return { c.cmd, c.cwd }
  end, changes)
end

H.test("a command with no prompt runs in the repo Neovim is in", function()
  reset()
  git.git_add_all()
  git.git_pull()
  H.eq({ { "git add .", "/first/sub" }, { "git pull", "/first/sub" } }, changed())
end)

H.test("what a picker listed is changed in the repo it was listed from", function()
  for _, case in ipairs({
    { git.git_stash_apply, "git stash apply h1" },
    { git.git_stash_drop, "git stash drop stash@{0}" },
    { git.git_reset_hard, "git reset --hard abc123" },
    { git.git_reset_soft, "git reset --soft abc123" },
    { git.git_cherry_pick, "git cherry-pick abc123" },
    { git.git_revert, "git revert abc123 --no-edit" },
  }) do
    reset()
    case[1]()
    move()
    picked.select(picked.items[1])
    H.flush()
    H.eq({ { case[2], "/first/sub" } }, changed())
  end
end)

H.test("branches are listed and changed in the flow repo", function()
  for _, case in ipairs({
    { git.git_checkout_branch, "git checkout x" },
    { git.git_delete_branch, "git branch -d x" },
    { git.git_merge_branch, "git merge x" },
    { git.git_reset_to_branch, "git reset --hard x" },
  }) do
    reset()
    case[1]()
    H.eq("/first", picked.root)
    move()
    -- checkout takes the ref and the short name, the others one of them
    picked.select("x", "x")
    H.eq({ { case[2], "/first/sub" } }, changed())
  end
end)

H.test("what follows a change stays in the flow repo", function()
  reset()
  git.git_checkout_branch()
  move()
  picked.select("x", "x")
  changes[1].after()
  H.eq({ "git pull", "/first/sub" }, changed()[2])

  reset()
  git.git_restore_all()
  move()
  changes[1].after()
  H.eq({ "git checkout .", "/first/sub" }, changed()[2])
end)

H.test("a picker reopens on the flow repo", function()
  reset()
  git.git_stash_drop()
  move()
  picked.select(picked.items[1])
  H.flush()
  changes[1].after()
  H.flush()
  H.eq({ "stash", "/first/sub" }, ran[#ran])

  reset()
  git.git_delete_branch()
  move()
  picked.select("x")
  changes[1].after()
  H.eq("/first", picked.root)
end)

H.test("a drop follows the stash that was picked, though its number has moved", function()
  reset()
  git.git_stash_drop()
  H.flush()
  stashes = "h2 stash@{0}: newer\nh1 stash@{1}: WIP\n"
  picked.select(picked.items[1])
  H.flush()
  H.eq({ { "git stash drop stash@{1}", "/first/sub" } }, changed())
end)

H.test("a stash that has gone is not replaced by the one now in its place", function()
  reset()
  git.git_stash_drop()
  H.flush()
  stashes = "h2 stash@{0}: newer\n"
  picked.select(picked.items[1])
  H.flush()
  H.eq({}, changed())
  assert(said[1] and said[1]:find("no longer", 1, true), vim.inspect(said))
end)

H.test("a commit action acts in the repo the log was read from", function()
  reset()
  git.git_log()
  move()
  picked.select(picked.items[1])

  for _, action in ipairs(picked.actions) do
    if action.text:find("Checkout", 1, true) then
      action.run(picked.item)
    end
  end

  H.eq({ { "git checkout abc123", "/first/sub" } }, changed())
end)

H.test("a typed name or message is used in the repo the prompt was opened in", function()
  reset()
  git.git_checkout_new_branch()
  move()
  typed("new")
  H.eq({ { "git checkout -b new", "/first/sub" } }, changed())

  reset()
  git.git_commit()
  move()
  typed("msg")
  H.flush()
  H.eq({ { "git commit -m msg", "/first/sub" } }, changed())
end)

H.test("a push stays in the repo whose branch was read", function()
  reset()
  git.git_push()
  move()
  H.eq({ { "git push", "/first/sub" } }, changed())
end)

H.test("amend prefills the whole message", function()
  reset()
  git.git_commit(true)
  H.flush()
  H.eq({ "title", "", "body" }, edited)
end)

H.test("amend with no commit to read says so, and prefills nothing", function()
  reset()
  log_ok = false
  git.git_commit(true)
  H.flush()
  H.eq(nil, edited)
  assert(said[1] and said[1]:find("Failed to read", 1, true), vim.inspect(said))
end)

H.done()
