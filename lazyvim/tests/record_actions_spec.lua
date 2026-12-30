package.path = "tests/?.lua;" .. package.path
local H = require("helpers")

local answer, log = "new", {}
local confirmed, menu = {}, nil

local function note(...)
  log[#log + 1] = table.concat(
    vim.tbl_map(function(v)
      return v == nil and "-" or tostring(v)
    end, { ... }),
    " | "
  )
end

local bound, reads = {}, {}
local repo = {
  head = function(callback)
    callback("feat")
  end,
  change = function(kind, cmd, w)
    if w.reads_github then
      reads[#reads + 1] = table.concat(cmd, " ")
    end
    note(kind, table.concat(cmd, " "), w.confirm or "", w.info_label or "", w.success_label or "", w.failed_label)
  end,
  run = function(cmd)
    note("read", table.concat(cmd, " "))
  end,
  terminal = function(cmd)
    note("terminal", table.concat(cmd, " "))
  end,
  diff = function(range)
    note("diff", range)
  end,
  gh_query = function(_, _, cb)
    cb(0)
  end,
  pick_reviewers = function(_, reply)
    reply(answer)
  end,
}

package.loaded["config.features.git.repo"] = {
  at = function(root)
    bound[#bound + 1] = root
    return repo
  end,
}
package.loaded["config.utils.picker"] = {
  resource_list = function(opts)
    confirmed[opts.name] = opts.on_confirm
    return function() end
  end,
  cached = function() end,
  menu_picker = function(items, on_confirm)
    on_confirm(items[1])
  end,
  action_menu = function(actions, ctx)
    menu = { actions = actions, ctx = ctx }
  end,
}
package.loaded["config.utils.input"] = {
  HL = {},
  custom_input = function(_, _, reply)
    reply(answer)
  end,
  editor_input = function(_, _, reply)
    reply(answer)
  end,
}
package.loaded["config.features.git.repo_gh"] = {
  resource = function()
    return {
      load = function(callback)
        callback({ { id = 3, name = "ci", state = "active", root = "/repo" } })
      end,
    }
  end,
}
for _, name in ipairs({ "prs", "runs", "account", "reviewers", "pr_create" }) do
  package.loaded["config.features.git." .. name] = {}
end
package.loaded["config.features.git.context"] = {
  notify_opts = {},
  branch = function(callback)
    callback("feat")
  end,
}

require("config.features.git.gh")
local actions = require("config.features.git.actions")

--- What each action of the open menu does, by its name.
local function all()
  local done = {}

  for _, action in ipairs(menu.actions) do
    log = {}
    action.run(menu.ctx)
    done[vim.trim((action.text:gsub("^[^%a]+", "")))] = log[1] or "-"
  end

  return done
end

local function pr_menu(reply)
  answer = reply
  confirmed.PRs({ _pr = { number = 5, title = "T", url = "u", baseRefName = "main", body = "", author = {} } })
  return all()
end

local function run_menu(reply)
  answer = reply
  confirmed.runs({ _run = { databaseId = 9, workflowName = "ci", url = "u" } })
  return all()
end

--- A change of a PR, as the repo hears it.
local function remote(cmd, info, success, failed, confirm)
  return table.concat({ "remote", "gh pr " .. cmd, confirm or "", info, success, failed }, " | ")
end

H.test("each PR action sends its command, and says so", function()
  local did = pr_menu("new")

  H.eq({
    ["Checkout"] = "local | gh pr checkout 5 |  | Checking out #5 T... | Checked out: #5 T | Failed to checkout: ",
    ["Open browser"] = "read | gh pr view 5 --web",
    ["Copy URL"] = "-",
    ["View diff"] = "local | gh pr checkout 5 |  |  |  | Failed to checkout for diff: ",
    ["Merge"] = remote("merge 5 --merge", "Merging #5 T...", "Merged: #5 T", "Failed to merge: "),
    ["Merge squash"] = remote(
      "merge 5 --squash",
      "Squash merging #5 T...",
      "Squash merged: #5 T",
      "Failed to squash merge: "
    ),
    ["Approve"] = remote("review 5 --approve", "", "Approved: #5 T", "Failed to approve: "),
    ["Comment"] = remote("comment 5 --body new", "", "Comment added to: #5 T", "Failed to add comment: "),
    ["Edit title"] = remote("edit 5 --title new", "", "Title updated: #5 T", "Failed to update title: "),
    ["Edit body"] = remote("edit 5 --body new", "", "Body updated: #5 T", "Failed to update body: "),
    ["Edit reviewers"] = remote(
      "edit 5 --add-reviewer new",
      "",
      "Reviewers updated: #5 T",
      "Failed to update reviewers: "
    ),
    ["Close PR"] = remote("close 5", "Closing #5 T...", "Closed: #5 T", "Failed to close: "),
    ["Convert to draft"] = remote("ready 5 --undo", "", "Converted to draft: #5 T", "Failed to convert to draft: "),
    ["Ready to review"] = remote("ready 5", "", "Marked ready for review: #5 T", "Failed to mark ready: "),
    ["View checks"] = "terminal | gh pr checks 5 --watch",
    ["Request changes"] = remote(
      "review 5 --request-changes --body new",
      "",
      "Requested changes: #5 T",
      "Failed to request changes: "
    ),
    ["Add label"] = remote("edit 5 --add-label new", "", "Label(s) added: #5 T", "Failed to add label: "),
    ["Reopen"] = remote("reopen 5", "", "Reopened: #5 T", "Failed to reopen: "),
  }, did)
end)

H.test("empty input sends nothing, except to clear a body", function()
  local did = pr_menu("")

  for _, name in ipairs({ "Comment", "Edit title", "Edit reviewers", "Request changes", "Add label" }) do
    H.eq("-", did[name])
  end

  H.eq(remote("edit 5 --body ", "", "Body updated: #5 T", "Failed to update body: "), did["Edit body"])
end)

H.test("each run action sends its command, and dangerous ones ask first", function()
  local did = run_menu(".")
  local label = "#9 (ci)"

  local function change(cmd, info, success, failed, confirm)
    return table.concat({ "runs", "gh run " .. cmd, confirm or "", info, success, failed }, " | ")
  end

  H.eq(
    change("rerun 9", "Re-running " .. label .. "...", "Re-run triggered: " .. label, "Failed to re-run: "),
    did["re-run"]
  )
  H.eq(
    change(
      "rerun --failed 9",
      "Re-running failed jobs for " .. label .. "...",
      "Re-run failed jobs triggered: " .. label,
      "Failed to re-run failed jobs: "
    ),
    did["re-run failed jobs"]
  )
  H.eq(
    change(
      "cancel 9",
      "Cancelling " .. label .. "...",
      "Cancelled: " .. label,
      "Failed to cancel: ",
      " 󰜺 Cancel run " .. label .. "?"
    ),
    did["cancel"]
  )
  H.eq(
    change(
      "delete 9",
      "Deleting " .. label .. "...",
      "Deleted: " .. label,
      "Failed to delete: ",
      " 󰧧 DELETE run " .. label .. "?"
    ),
    did["delete"]
  )
  H.eq("terminal | gh run view 9 --log", did["view log"])
  H.eq("terminal | gh run view 9 --log-failed", did["view log (failed)"])
  H.eq("terminal | gh run watch 9", did["watch live"])
  H.eq("terminal | gh run view 9", did["view jobs"])
  H.eq("read | gh run view 9 --web", did["open in browser"])
  H.eq("read", did["download artifacts"]:sub(1, 4))
end)

H.test("dispatching a workflow runs it on the checked out branch", function()
  log = {}
  actions.gh_workflow_dispatch()

  H.eq({
    "runs | gh workflow run 3 --ref feat |  | Dispatching ci on feat... | Triggered ci on feat | Failed to dispatch workflow: ",
  }, log)
end)

H.test("the actions of a listed record act in the repo it was listed from", function()
  bound = {}
  confirmed.PRs({ _pr = { number = 5, title = "T", root = "/pr" } })
  confirmed.runs({ _run = { databaseId = 9, root = "/run" } })
  actions.gh_workflow_dispatch()

  H.eq({ "/pr", "/run", "/repo" }, bound)
end)

H.test("only checking a PR out leaves GitHub as it was", function()
  reads = {}
  pr_menu("new")
  run_menu(".")

  H.eq({ "gh pr checkout 5", "gh pr checkout 5" }, reads)
end)

H.done()
