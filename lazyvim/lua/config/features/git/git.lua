-- Git command operations (add, checkout, stash, reset, commit, push, log, ...)
-- Each opens its flow repo first: what it lists, asks and changes is there.
local input = require("config.utils.input")
local pickers = require("config.utils.picker")
local repository = require("config.features.git.repo")
local custom_input = input.custom_input
local editor_input = input.editor_input
local HL = input.HL
local context = require("config.features.git.context")
local notify_opts = context.notify_opts

local M = {}

--- One item per output line.
local function list_lines(repo, cmd, what, to_item, callback)
  repo.query(cmd, function(lines, err)
    if not lines then
      vim.notify("Failed to get " .. what .. ": " .. err, vim.log.levels.ERROR, notify_opts)
      return
    end

    callback(vim.tbl_map(to_item, lines))
  end, { parse = "lines" })
end

local function get_recent_commits(repo, limit, callback)
  list_lines(repo, { "git", "log", "--oneline", "--max-count=" .. limit }, "commits", function(line)
    return { text = line, _hash = line:match("^(%S+)") }
  end, callback)
end

local function format_commit(item)
  local hash, rest = item.text:match("^(%S+)%s+(.*)$")

  return {
    { (hash or item.text) .. " ", "DiagnosticInfo" },
    { rest or "", "Normal" },
  }
end

--- A stash is known by its commit: `stash@{n}` moves when another is pushed or dropped.
local function list_stashes(repo, callback)
  list_lines(repo, { "git", "stash", "list", "--format=%H %gd: %gs" }, "stashes", function(line)
    local hash, text = line:match("^(%S+) (.*)$")
    return { text = text, hash = hash, ref = text:match("^(stash@{%d+})") }
  end, callback)
end

local function get_stashes(repo, callback)
  list_stashes(repo, function(items)
    if #items == 0 then
      vim.notify("No stashes found", vim.log.levels.INFO, notify_opts)
      return
    end

    callback(items)
  end)
end

local function stash_picker(repo, title, on_confirm, title_hl)
  get_stashes(repo, function(items)
    pickers.menu_picker(items, on_confirm, {
      title = { { " " .. title, title_hl or "DiagnosticInfo" } },
      width = 0.55,
      format = function(item, _)
        local ref = item.text:match("^(stash@{%d+})")
        if ref then
          local rest = item.text:sub(#ref + 3)
          return {
            { ref, "DiagnosticInfo" },
            { ": " .. rest, "Comment" },
          }
        end
        return { { item.text, "Comment" } }
      end,
    })
  end)
end

local function pull(repo)
  repo.change("local", { "git", "pull" }, {
    info_label = "Pulling...",
    success_label = "Pull successful",
    failed_label = "Pull failed: ",
  })
end

function M.git_add_all()
  repository.here().change("local", { "git", "add", "." }, {
    success_label = "All changes staged successfully",
    failed_label = "Failed to stage changes: ",
  })
end

function M.git_checkout_branch()
  local repo = repository.here()

  repo.branch_picker({
    title = "  Select branch ",
    on_confirm = function(_, branch)
      repo.change("local", { "git", "checkout", branch }, {
        after = function()
          pull(repo)
        end,
        success_label = "Checked out " .. branch,
        failed_label = "Failed to checkout branch: ",
      })
    end,
  })
end

function M.git_checkout_new_branch()
  local repo = repository.here()

  local function on_input(branch_name)
    if branch_name and branch_name ~= "" then
      repo.change("local", { "git", "checkout", "-b", branch_name }, {
        success_label = "Created and checked out " .. branch_name,
        failed_label = "Failed to create branch: ",
      })
    end
  end

  custom_input("  New branch name ", {}, on_input)
end

local function delete_branch(repo)
  repo.branch_picker({
    title = "  Delete branch ",
    title_hl = "DiagnosticError",
    exclude_current = true,
    local_only = true, -- `git branch -d` cannot delete a remote-only branch
    format = function(item, _)
      local parts = vim.split(item.text, "/")
      if #parts > 1 then
        local prefix = table.concat(vim.list_slice(parts, 1, #parts - 1), "/") .. "/"

        return {
          { prefix, "Comment" },
          { parts[#parts], "DiagnosticError" },
        }
      end
      return { { item.text, "DiagnosticError" } }
    end,
    on_confirm = function(branch)
      repo.change("local", { "git", "branch", "-d", branch }, {
        after = function()
          delete_branch(repo)
        end,
        success_label = "Deleted " .. branch,
        failed_label = "Failed to delete branch (use -D to force): ",
      })
    end,
  })
end

function M.git_delete_branch()
  delete_branch(repository.here())
end

local function reset_hard(repo, ref)
  repo.change("local", { "git", "reset", "--hard", ref }, {
    confirm = " 󱄌 git reset --hard " .. ref .. "?",
    success_label = "Hard reset to " .. ref .. " successful",
    failed_label = "Hard reset failed: ",
  })
end

local function cherry_pick(repo, hash)
  repo.change("local", { "git", "cherry-pick", hash }, {
    info_label = "Cherry-picking " .. hash .. "...",
    success_label = "Cherry-picked " .. hash,
    failed_label = "Failed to cherry-pick: ",
  })
end

local function revert(repo, hash)
  repo.change("local", { "git", "revert", hash, "--no-edit" }, {
    success_label = "Reverted " .. hash,
    failed_label = "Failed to revert: ",
  })
end

local COMMIT_ACTIONS = {
  {
    text = " View diff",
    hl = HL.info,
    run = function(commit)
      commit.repo.diff(commit.hash .. "^!")
    end,
  },
  {
    text = " Copy hash",
    hl = HL.info,
    run = function(commit)
      vim.fn.setreg("+", commit.hash)
      vim.notify("Copied: " .. commit.hash, vim.log.levels.INFO, notify_opts)
    end,
  },
  {
    text = "󰿄 Checkout",
    hl = HL.ok,
    run = function(commit)
      commit.repo.change("local", { "git", "checkout", commit.hash }, {
        success_label = "Checked out " .. commit.hash,
        failed_label = "Failed to checkout: ",
      })
    end,
  },
  {
    text = " Cherry-pick",
    hl = HL.warn,
    run = function(commit)
      cherry_pick(commit.repo, commit.hash)
    end,
  },
  {
    text = " Revert",
    hl = HL.warn,
    run = function(commit)
      revert(commit.repo, commit.hash)
    end,
  },
  {
    text = "󰑓 Reset --hard here",
    hl = HL.err,
    run = function(commit)
      reset_hard(commit.repo, commit.hash)
    end,
  },
}

---@param on_confirm fun(repo: table, hash: string)
local function choose_commit(title, title_hl, on_confirm)
  local repo = repository.here()

  get_recent_commits(repo, 30, function(commits)
    pickers.menu_picker(commits, function(item)
      on_confirm(repo, item._hash)
    end, {
      title = { { title, title_hl } },
      width = 0.55,
      format = format_commit,
    })
  end)
end

function M.git_cherry_pick()
  choose_commit(" Cherry-pick", "DiagnosticWarn", cherry_pick)
end

function M.git_cherry_pick_abort()
  repository.here().change("local", { "git", "cherry-pick", "--abort" }, {
    success_label = "Cherry-pick aborted",
    failed_label = "Failed to abort cherry-pick: ",
  })
end

function M.git_revert()
  choose_commit(" Revert", "DiagnosticWarn", revert)
end

function M.get_current_file_history()
  local current_file = vim.fn.expand("%:.")
  vim.cmd("DiffviewFileHistory " .. vim.fn.fnameescape(current_file))
end

function M.git_stash_push()
  repository.here().change("local", { "git", "stash", "push", "-u" }, {
    success_label = "Stash pushed successful",
    failed_label = "Stash push failed: ",
  })
end

function M.git_stash_apply()
  local repo = repository.here()

  stash_picker(repo, "Apply stash", function(item)
    repo.change("local", { "git", "stash", "apply", item.hash }, {
      success_label = "Stash applied: " .. item.ref,
      failed_label = "Failed to apply stash: ",
    })
  end, "DiagnosticOk")
end

local function stash_drop(repo)
  stash_picker(repo, "Drop stash", function(item)
    -- `git stash drop` takes a number only, so ask which one the picked stash has now
    list_stashes(repo, function(now)
      local found = vim.iter(now):find(function(stash)
        return stash.hash == item.hash
      end)

      if not found then
        vim.notify("That stash is no longer there: " .. item.text, vim.log.levels.WARN, notify_opts)
        return
      end

      repo.change("local", { "git", "stash", "drop", found.ref }, {
        after = function()
          stash_drop(repo)
        end,
        success_label = "Stash dropped: " .. found.ref,
        failed_label = "Failed to drop stash: ",
      })
    end)
  end, "DiagnosticError")
end

function M.git_stash_drop()
  stash_drop(repository.here())
end

function M.git_reset_hard()
  choose_commit(" Reset --hard", "DiagnosticError", reset_hard)
end

function M.git_reset_to_branch()
  local repo = repository.here()

  repo.branch_picker({
    title = " Reset --hard to branch",
    title_hl = "DiagnosticError",
    exclude_current = true,
    on_confirm = function(ref)
      reset_hard(repo, ref)
    end,
  })
end

function M.git_reset_soft()
  choose_commit(" Reset --soft", "DiagnosticWarn", function(repo, hash)
    repo.change("local", { "git", "reset", "--soft", hash }, {
      success_label = "Soft reset to " .. hash .. " successful",
      failed_label = "Soft reset failed: ",
    })
  end)
end

function M.git_restore_staged()
  repository.here().change("local", { "git", "restore", "--staged", "." }, {
    success_label = "Restored successful",
    failed_label = "Restore failed: ",
  })
end

function M.git_restore_all()
  local repo = repository.here()

  repo.change("local", { "git", "clean", "-f" }, {
    confirm = " 󰅝 git clean -f + checkout ?",
    quiet = true,
    failed_label = "Failed to clean: ",
    after = function()
      repo.change("local", { "git", "checkout", "." }, {
        success_label = "Git cleaned",
        failed_label = "Failed to checkout: ",
      })
    end,
  })
end

function M.git_pull()
  pull(repository.here())
end

function M.git_push(force)
  local repo = repository.here()

  repo.head(function(branch)
    local push_args = { "git", "push" }

    if force then
      table.insert(push_args, "--force-with-lease")
    end

    repo.change("remote", push_args, {
      info_label = "Pushing to: " .. branch .. "...",
      success_label = "Pushed to: " .. branch,
      failed_label = "Failed to push: ",
    })
  end)
end

-- messages of commits that failed, by repo, so that they need not be typed again
local unsent = { commit = {}, amend = {} }

function M.git_commit(amend)
  local repo = repository.here()
  local kept = unsent[amend and "amend" or "commit"]
  local amended -- the message of the commit being amended

  repo.head(function(branch)
    local function on_input(msg)
      if msg and msg ~= "" then
        vim.schedule(function()
          vim.cmd("DiffviewClose")

          local commit_args = { "git", "commit" }

          if amend then
            table.insert(commit_args, "--amend")
          end

          table.insert(commit_args, "-m")
          table.insert(commit_args, msg)

          repo.change("local", commit_args, {
            info_label = "Committing...",
            success_label = "Committed successfully",
            failed_label = "Commit failed: ",
            after = function()
              kept[repo.root] = nil
            end,
            on_failure = function()
              kept[repo.root] = { message = msg, amended = amended }
            end,
          })
        end)
      end
    end

    if amend then
      -- the whole message, so that amending keeps the body
      repo.query({ "git", "log", "-1", "--pretty=%B" }, function(message, err)
        if not message then
          vim.notify("Failed to read the last commit: " .. err, vim.log.levels.ERROR, notify_opts)
          return
        end

        amended = message
        local failed = kept[repo.root]

        -- not onto another commit than the one it was written for
        if failed and failed.amended == message then
          message = failed.message
        end

        editor_input("  Amend commit — <C-CR> confirm ", vim.split(message, "\n", { plain = true }), on_input)
      end)
    else
      local failed = kept[repo.root]

      custom_input("  Commit to " .. branch .. " ", { default = failed and failed.message }, on_input)
    end
  end)
end

function M.git_commit_amend()
  M.git_commit(true)
end

function M.git_diff_branch()
  local repo = repository.here()

  repo.branch_picker({
    title = "  Diff branch ",
    on_confirm = function(branch)
      repo.diff(vim.fn.fnameescape(branch))
    end,
  })
end

function M.git_fetch()
  repository.here().change("local", { "git", "fetch", "--prune" }, {
    info_label = "Fetching (prune)...",
    success_label = "Fetched and pruned remote-tracking refs",
    failed_label = "Fetch failed: ",
  })
end

function M.git_merge_branch()
  local repo = repository.here()

  repo.branch_picker({
    title = "  Merge branch ",
    exclude_current = true,
    on_confirm = function(branch)
      repo.change("local", { "git", "merge", branch }, {
        info_label = "Merging " .. branch .. "...",
        success_label = "Merged " .. branch,
        failed_label = "Merge failed (resolve conflicts): ",
      })
    end,
  })
end

function M.git_blame()
  local file = vim.fn.expand("%:p")

  if file == "" then
    vim.notify("No file in buffer", vim.log.levels.WARN, notify_opts)
    return
  end

  local line = vim.fn.line(".")

  -- a file's flow repo is its own, which need not be the one Neovim is in
  local repo = repository.at(vim.fs.dirname(file))

  repo.query({ "git", "blame", "-L", line .. "," .. line, "--", vim.fs.basename(file) }, function(blame, err)
    if not blame then
      vim.notify("Blame failed: " .. err, vim.log.levels.ERROR, notify_opts)
      return
    end

    vim.notify(blame, vim.log.levels.INFO, notify_opts)
  end)
end

function M.git_log()
  local repo = repository.here()

  get_recent_commits(repo, 50, function(commits)
    pickers.menu_picker(commits, function(item)
      pickers.action_menu(COMMIT_ACTIONS, { repo = repo, hash = item._hash }, {
        title = "  Commit " .. item._hash,
        height = 0.4,
      })
    end, {
      title = { { "  Commit log ", "DiagnosticInfo" } },
      width = 0.8,
      format = format_commit,
    })
  end)
end

return M
