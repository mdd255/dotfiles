-- Git command operations (add, checkout, stash, reset, commit, push, log, ...)
local input = require("config.utils.input")
local exec = require("config.utils.exec")
local cache = require("config.cache")
local pickers = require("config.utils.picker")
local change = require("config.features.git.change")
local custom_input = input.custom_input
local editor_input = input.editor_input
local HL = input.HL
local context = require("config.features.git.context")
local notify_opts = context.notify_opts
local branch_picker = require("config.features.git.branches").branch_picker

local M = {}

--- One item per output line.
local function list_lines(cmd, what, to_item, callback)
  exec.query(cmd, { parse = "lines" }, function(lines, err)
    if not lines then
      vim.notify("Failed to get " .. what .. ": " .. err, vim.log.levels.ERROR, notify_opts)
      return
    end

    callback(vim.tbl_map(to_item, lines))
  end)
end

local function get_recent_commits(limit, callback)
  list_lines({ "git", "log", "--oneline", "--max-count=" .. limit }, "commits", function(line)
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

local function get_stashes(callback)
  list_lines({ "git", "stash", "list" }, "stashes", function(line)
    return { text = line, ref = line:match("^(stash@{%d+})") }
  end, function(items)
    if #items == 0 then
      vim.notify("No stashes found", vim.log.levels.INFO, notify_opts)
      return
    end

    callback(items)
  end)
end

local function stash_picker(title, on_confirm, title_hl)
  get_stashes(function(items)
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

function M.git_add_all()
  change("local", { "git", "add", "." }, {
    success_label = "All changes staged successfully",
    failed_label = "Failed to stage changes: ",
  })
end

function M.git_checkout_branch()
  branch_picker({
    title = "  Select branch ",
    on_confirm = function(_, branch)
      change("local", { "git", "checkout", branch }, {
        after = M.git_pull,
        success_label = "Checked out " .. branch,
        failed_label = "Failed to checkout branch: ",
      })
    end,
  })
end

function M.git_checkout_new_branch()
  local function on_input(branch_name)
    if branch_name and branch_name ~= "" then
      change("local", { "git", "checkout", "-b", branch_name }, {
        success_label = "Created and checked out " .. branch_name,
        failed_label = "Failed to create branch: ",
      })
    end
  end

  custom_input("  New branch name ", {}, on_input)
end

function M.git_delete_branch()
  branch_picker({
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
      change("local", { "git", "branch", "-d", branch }, {
        after = M.git_delete_branch,
        success_label = "Deleted " .. branch,
        failed_label = "Failed to delete branch (use -D to force): ",
      })
    end,
  })
end

local function reset_hard(ref)
  change("local", { "git", "reset", "--hard", ref }, {
    confirm = " 󱄌 git reset --hard " .. ref .. "?",
    success_label = "Hard reset to " .. ref .. " successful",
    failed_label = "Hard reset failed: ",
  })
end

local function cherry_pick(hash)
  change("local", { "git", "cherry-pick", hash }, {
    info_label = "Cherry-picking " .. hash .. "...",
    success_label = "Cherry-picked " .. hash,
    failed_label = "Failed to cherry-pick: ",
  })
end

local function revert(hash)
  change("local", { "git", "revert", hash, "--no-edit" }, {
    success_label = "Reverted " .. hash,
    failed_label = "Failed to revert: ",
  })
end

local COMMIT_ACTIONS = {
  {
    text = " View diff",
    hl = HL.info,
    run = function(hash)
      vim.cmd("DiffviewOpen " .. hash .. "^!")
    end,
  },
  {
    text = " Copy hash",
    hl = HL.info,
    run = function(hash)
      vim.fn.setreg("+", hash)
      vim.notify("Copied: " .. hash, vim.log.levels.INFO, notify_opts)
    end,
  },
  {
    text = "󰿄 Checkout",
    hl = HL.ok,
    run = function(hash)
      change("local", { "git", "checkout", hash }, {
        success_label = "Checked out " .. hash,
        failed_label = "Failed to checkout: ",
      })
    end,
  },
  { text = " Cherry-pick", hl = HL.warn, run = cherry_pick },
  { text = " Revert", hl = HL.warn, run = revert },
  { text = "󰑓 Reset --hard here", hl = HL.err, run = reset_hard },
}

local function choose_commit(title, title_hl, on_confirm)
  get_recent_commits(30, function(commits)
    pickers.menu_picker(commits, function(item)
      on_confirm(item._hash)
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
  change("local", { "git", "cherry-pick", "--abort" }, {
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
  change("local", { "git", "stash", "push", "-u" }, {
    success_label = "Stash pushed successful",
    failed_label = "Stash push failed: ",
  })
end

function M.git_status()
  exec.exec_async({ "git", "status", "--short" }, {
    notify = notify_opts,
    success_label = "Git status:",
    failed_label = "Failed to get status: ",
  })
end

function M.git_stash_apply()
  stash_picker("Apply stash", function(item)
    change("local", { "git", "stash", "apply", item.ref }, {
      success_label = "Stash applied: " .. item.ref,
      failed_label = "Failed to apply stash: ",
    })
  end, "DiagnosticOk")
end

function M.git_stash_drop()
  stash_picker("Drop stash", function(item)
    change("local", { "git", "stash", "drop", item.ref }, {
      after = M.git_stash_drop,
      success_label = "Stash dropped: " .. item.ref,
      failed_label = "Failed to drop stash: ",
    })
  end, "DiagnosticError")
end

function M.git_reset_hard()
  choose_commit(" Reset --hard", "DiagnosticError", reset_hard)
end

function M.git_reset_to_branch()
  branch_picker({
    title = " Reset --hard to branch",
    title_hl = "DiagnosticError",
    exclude_current = true,
    on_confirm = reset_hard,
  })
end

function M.git_reset_soft()
  choose_commit(" Reset --soft", "DiagnosticWarn", function(hash)
    change("local", { "git", "reset", "--soft", hash }, {
      success_label = "Soft reset to " .. hash .. " successful",
      failed_label = "Soft reset failed: ",
    })
  end)
end

function M.git_restore_staged()
  change("local", { "git", "restore", "--staged", "." }, {
    success_label = "Restored successful",
    failed_label = "Restore failed: ",
  })
end

function M.git_restore_all()
  change("local", { "git", "clean", "-f" }, {
    confirm = " 󰅝 git clean -f + checkout ?",
    quiet = true,
    failed_label = "Failed to clean: ",
    after = function()
      change("local", { "git", "checkout", "." }, {
        success_label = "Git cleaned",
        failed_label = "Failed to checkout: ",
      })
    end,
  })
end

function M.git_pull()
  change("local", { "git", "pull" }, {
    info_label = "Pulling...",
    success_label = "Pull successful",
    failed_label = "Pull failed: ",
  })
end

function M.git_push(force)
  -- the branch is pushed from the repo it was read in
  local root = cache.root()

  context.branch(function(branch)
    local push_args = { "git", "push" }

    if force then
      table.insert(push_args, "--force-with-lease")
    end

    change("remote", push_args, {
      cwd = root,
      info_label = "Pushing to: " .. branch .. "...",
      success_label = "Pushed to: " .. branch,
      failed_label = "Failed to push: ",
    })
  end, root)
end

function M.git_commit(amend)
  context.branch(function(branch)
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

          change("local", commit_args, {
            info_label = "Committing...",
            success_label = "Committed successfully",
            failed_label = "Commit failed: ",
          })
        end)
      end
    end

    if amend then
      -- the whole message, so that amending keeps the body
      exec.query({ "git", "log", "-1", "--pretty=%B" }, {}, function(message, err)
        if not message then
          vim.notify("Failed to read the last commit: " .. err, vim.log.levels.ERROR, notify_opts)
          return
        end

        editor_input("  Amend commit — <C-CR> confirm ", vim.split(message, "\n", { plain = true }), on_input)
      end)
    else
      custom_input("  Commit to " .. branch .. " ", {}, on_input)
    end
  end)
end

function M.git_commit_amend()
  M.git_commit(true)
end

function M.git_diff_branch()
  branch_picker({
    title = "  Diff branch ",
    on_confirm = function(branch)
      vim.cmd("DiffviewOpen " .. vim.fn.fnameescape(branch))
    end,
  })
end

function M.git_fetch()
  change("local", { "git", "fetch", "--prune" }, {
    info_label = "Fetching (prune)...",
    success_label = "Fetched and pruned remote-tracking refs",
    failed_label = "Fetch failed: ",
  })
end

function M.git_merge_branch()
  branch_picker({
    title = "  Merge branch ",
    exclude_current = true,
    on_confirm = function(branch)
      change("local", { "git", "merge", branch }, {
        info_label = "Merging " .. branch .. "...",
        success_label = "Merged " .. branch,
        failed_label = "Merge failed (resolve conflicts): ",
      })
    end,
  })
end

function M.git_blame()
  local file = vim.fn.expand("%:.")

  if file == "" then
    vim.notify("No file in buffer", vim.log.levels.WARN, notify_opts)
    return
  end

  local line = vim.fn.line(".")

  exec.query({ "git", "blame", "-L", line .. "," .. line, "--", file }, {}, function(blame, err)
    if not blame then
      vim.notify("Blame failed: " .. err, vim.log.levels.ERROR, notify_opts)
      return
    end

    vim.notify(blame, vim.log.levels.INFO, notify_opts)
  end)
end

function M.git_log()
  get_recent_commits(50, function(commits)
    pickers.menu_picker(commits, function(item)
      pickers.action_menu(COMMIT_ACTIONS, item._hash, nil, {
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
