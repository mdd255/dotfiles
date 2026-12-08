-- Git command operations (add, checkout, stash, reset, commit, push, log, ...)
local utils = require("config.utils")
local exec_async = utils.exec_async
local custom_layout = utils.custom_layout
local custom_input = utils.custom_input
local HL = utils.HL
local snacks = require("snacks")
local shared = require("config.git-functions.utils")
local notify_opts = shared.notify_opts
local fetch_current_branch = shared.fetch_current_branch
local invalidate_current_branch = shared.invalidate_current_branch
local with_ssh_passphrase = shared.with_ssh_passphrase
local branch_picker = shared.branch_picker

local M = {}

local function get_recent_commits(limit)
  return utils.system_async(
    { "git", "log", "--oneline", "--max-count=" .. (limit or 30) },
    notify_opts,
    "Failed to get commits",
    function(out)
      local commits = {}
      for line in out:gmatch("[^\r\n]+") do
        if line ~= "" then
          table.insert(commits, line)
        end
      end
      return commits
    end
  )
end

local function get_stashes()
  return utils.system_async({ "git", "stash", "list" }, notify_opts, "Failed to get stashes", function(out)
    local items = {}
    for line in out:gmatch("[^\r\n]+") do
      if line ~= "" then
        table.insert(items, { text = line, ref = line:match("^(stash@{%d+})") })
      end
    end
    if #items == 0 then
      vim.notify("No stashes found", vim.log.levels.INFO, notify_opts)
      return nil
    end
    return items
  end)
end

local function stash_picker(title, on_confirm, title_hl)
  get_stashes()(function(items)
    if not items then
      return
    end

    utils.menu_picker(items, on_confirm, {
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
  exec_async({ "git", "add", "." }, {
    notify = notify_opts,
    success_label = "All changes staged successfully",
    failed_label = "Failed to stage changes: ",
  })
end

function M.git_checkout_branch()
  branch_picker({
    title = "  Select branch ",
    on_confirm = function(branch)
      exec_async({ "git", "checkout", branch }, {
        notify = notify_opts,
        success_label = "Checked out " .. branch,
        failed_label = "Failed to checkout branch: ",
        on_success = invalidate_current_branch,
      })
    end,
  })
end

function M.git_checkout_new_branch()
  local function on_input(branch_name)
    if branch_name and branch_name ~= "" then
      exec_async({ "git", "checkout", "-b", branch_name }, {
        notify = notify_opts,
        success_label = "Created and checked out " .. branch_name,
        failed_label = "Failed to create branch: ",
        on_success = invalidate_current_branch,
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
      exec_async({ "git", "branch", "-d", branch }, {
        notify = notify_opts,
        success_label = "Deleted " .. branch,
        failed_label = "Failed to delete branch (use -D to force): ",
        on_success = function()
          vim.schedule(M.git_delete_branch)
        end,
      })
    end,
  })
end

function M.git_cherry_pick()
  local function on_commit_selected(selected)
    if selected then
      local hash = selected:match("^(%S+)")

      exec_async({ "git", "cherry-pick", hash }, {
        notify = notify_opts,
        info_label = "Cherry-picking " .. hash .. "...",
        success_label = "Cherry-picked " .. hash,
        failed_label = "Failed to cherry-pick: ",
      })
    end
  end

  get_recent_commits(30)(function(commits)
    if not commits then
      return
    end

    vim.ui.select(commits, { prompt = " Select commit to cherry-pick: " }, on_commit_selected)
  end)
end

function M.git_cherry_pick_abort()
  exec_async({ "git", "cherry-pick", "--abort" }, {
    notify = notify_opts,
    success_label = "Cherry-pick aborted",
    failed_label = "Failed to abort cherry-pick: ",
  })
end

function M.git_revert()
  local function on_commit_selected(selected)
    if selected then
      local hash = selected:match("^(%S+)")

      exec_async({ "git", "revert", hash, "--no-edit" }, {
        notify = notify_opts,
        success_label = "Reverted " .. hash,
        failed_label = "Failed to revert: ",
      })
    end
  end

  get_recent_commits(30)(function(commits)
    if not commits then
      return
    end

    vim.ui.select(commits, { prompt = "Select commit to revert: " }, on_commit_selected)
  end)
end

function M.get_current_file_history()
  local current_file = vim.fn.expand("%:.")
  vim.cmd("DiffviewFileHistory " .. vim.fn.fnameescape(current_file))
end

function M.git_stash_push()
  exec_async({ "git", "stash", "push", "-u" }, {
    notify = notify_opts,
    success_label = "Stash pushed successful",
    failed_label = "Stash push failed",
  })
end

function M.git_status()
  exec_async({ "git", "status", "--short" }, {
    notify = notify_opts,
    success_label = "Git status:",
    failed_label = "Failed to get status: ",
  })
end

function M.git_stash_apply()
  stash_picker("Apply stash", function(item)
    exec_async({ "git", "stash", "apply", item.ref }, {
      notify = notify_opts,
      success_label = "Stash applied: " .. item.ref,
      failed_label = "Failed to apply stash: ",
    })
  end, "DiagnosticOk")
end

function M.git_stash_drop()
  stash_picker("Drop stash", function(item)
    exec_async({ "git", "stash", "drop", item.ref }, {
      notify = notify_opts,
      success_label = "Stash dropped: " .. item.ref,
      failed_label = "Failed to drop stash: ",
      on_success = function()
        vim.schedule(M.git_stash_drop)
      end,
    })
  end, "DiagnosticError")
end

local function reset_picker(title, title_hl, on_confirm)
  get_recent_commits(30)(function(commits)
    if not commits then
      return
    end

    local items = {}

    for _, line in ipairs(commits) do
      table.insert(items, { text = line, _hash = line:match("^(%S+)") })
    end

    utils.menu_picker(items, function(item)
      on_confirm(item._hash)
    end, {
      title = { { title, title_hl } },
      width = 0.55,
      format = function(item, _)
        if item._hash == "HEAD" then
          return { { item.text, "DiagnosticWarn" } }
        end

        local hash, rest = item.text:match("^(%S+)%s+(.*)$")

        return {
          { (hash or item.text) .. " ", "DiagnosticInfo" },
          { rest or "", "Normal" },
        }
      end,
    })
  end)
end

function M.git_reset_hard()
  reset_picker(" Reset --hard", "DiagnosticError", function(hash)
    utils.confirm_dangerous("  git reset --hard " .. hash .. "?", function()
      exec_async({ "git", "reset", "--hard", hash }, {
        notify = notify_opts,
        success_label = "Hard reset to " .. hash .. " successful",
        failed_label = "Hard reset failed: ",
      })
    end)
  end)
end

function M.git_reset_to_branch()
  branch_picker({
    title = " Reset --hard to branch",
    title_hl = "DiagnosticError",
    exclude_current = true,
    on_confirm = function(branch)
      utils.confirm_dangerous("  git reset --hard " .. branch .. "?", function()
        exec_async({ "git", "reset", "--hard", branch }, {
          notify = notify_opts,
          success_label = "Hard reset to " .. branch .. " successful",
          failed_label = "Hard reset failed: ",
        })
      end)
    end,
  })
end

function M.git_reset_soft()
  reset_picker(" Reset --soft", "DiagnosticWarn", function(hash)
    exec_async({ "git", "reset", "--soft", hash }, {
      notify = notify_opts,
      success_label = "Soft reset to " .. hash .. " successful",
      failed_label = "Soft reset failed: ",
    })
  end)
end

function M.git_restore_staged()
  exec_async({ "git", "restore", "--staged", "." }, {
    notify = notify_opts,
    success_label = "Restored successful",
    failed_label = "Restore failed",
  })
end

function M.git_restore_all()
  utils.confirm_dangerous(" 󰅝 git clean -f + checkout ?", function()
    exec_async({ "git", "clean", "-f" }, {
      notify = notify_opts,
      suppress_notify = true,
      failed_label = "Failed to clean: ",
      on_success = function()
        exec_async({ "git", "checkout", "." }, {
          notify = notify_opts,
          success_label = "Git cleaned",
          failed_label = "Failed to checkout: ",
        })
      end,
    })
  end)
end

function M.git_pull()
  with_ssh_passphrase(function(env, cleanup)
    exec_async({ "git", "pull" }, {
      notify = notify_opts,
      env = env,
      info_label = "Pulling...",
      success_label = "Pull successful",
      failed_label = "Pull failed: ",
      on_success = cleanup,
      on_failure = cleanup,
    })
  end)
end

function M.close_diffview()
  vim.cmd("DiffviewClose")
end

function M.git_push(force)
  fetch_current_branch(function(branch)
    local push_args = { "git", "push" }

    if force then
      table.insert(push_args, "--force")
    end

    with_ssh_passphrase(function(env, cleanup)
      exec_async(push_args, {
        notify = notify_opts,
        env = env,
        info_label = "Pushing to: " .. branch .. "...",
        success_label = "Pushed to: " .. branch,
        failed_label = "Failed to push: ",
        on_success = cleanup,
        on_failure = cleanup,
      })
    end)
  end)
end

function M.git_commit(amend)
  fetch_current_branch(function(branch)
    local default_msg = ""

    if amend then
      default_msg = vim.fn.system("git log -1 --pretty=%s"):gsub("\n$", "")
    end

    local function on_input(msg)
      if msg and msg ~= "" then
        vim.schedule(function()
          M.close_diffview()

          local commit_args = { "git", "commit" }

          if amend then
            table.insert(commit_args, "--amend")
          end

          table.insert(commit_args, "-m")
          table.insert(commit_args, msg)

          exec_async(commit_args, {
            notify = notify_opts,
            info_label = "Committing...",
            success_label = "Committed successfully",
            failed_label = "Commit failed: ",
            on_success = function()
              M.git_push(amend)
            end,
          })
        end)
      end
    end

    custom_input(
      amend and "  Amend commit " or "  Commit to " .. branch .. " ",
      { default = default_msg },
      on_input
    )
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
  with_ssh_passphrase(function(env, cleanup)
    exec_async({ "git", "fetch", "--prune" }, {
      notify = notify_opts,
      env = env,
      info_label = "Fetching (prune)...",
      success_label = "Fetched and pruned remote-tracking refs",
      failed_label = "Fetch failed: ",
      on_success = cleanup,
      on_failure = cleanup,
    })
  end)
end

function M.git_merge_branch()
  branch_picker({
    title = "  Merge branch ",
    exclude_current = true,
    on_confirm = function(branch)
      exec_async({ "git", "merge", branch }, {
        notify = notify_opts,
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

  utils.run({ "git", "blame", "-L", line .. "," .. line, "--", file }, {}, function(res)
    if res.code ~= 0 then
      vim.notify("Blame failed: " .. (res.stderr or "unknown error"), vim.log.levels.ERROR, notify_opts)
      return
    end

    vim.notify(vim.trim(res.stdout or ""), vim.log.levels.INFO, notify_opts)
  end)
end

local COMMIT_ACTIONS = {
  { text = " View diff", key = "diff", hl = HL.info },
  { text = " Copy hash", key = "copy", hl = HL.info },
  { text = "󰿄 Checkout", key = "checkout", hl = HL.ok },
  { text = " Cherry-pick", key = "cherry", hl = HL.warn },
  { text = " Revert", key = "revert", hl = HL.warn },
  { text = "󰑓 Reset --hard here", key = "reset_hard", hl = HL.err },
}

local function handle_commit_action(action_key, hash)
  if action_key == "diff" then
    vim.cmd("DiffviewOpen " .. hash .. "^!")
  elseif action_key == "copy" then
    vim.fn.setreg("+", hash)
    vim.notify("Copied: " .. hash, vim.log.levels.INFO, notify_opts)
  elseif action_key == "checkout" then
    exec_async({ "git", "checkout", hash }, {
      notify = notify_opts,
      success_label = "Checked out " .. hash,
      failed_label = "Failed to checkout: ",
      on_success = invalidate_current_branch,
    })
  elseif action_key == "cherry" then
    exec_async({ "git", "cherry-pick", hash }, {
      notify = notify_opts,
      info_label = "Cherry-picking " .. hash .. "...",
      success_label = "Cherry-picked " .. hash,
      failed_label = "Failed to cherry-pick: ",
    })
  elseif action_key == "revert" then
    exec_async({ "git", "revert", hash, "--no-edit" }, {
      notify = notify_opts,
      success_label = "Reverted " .. hash,
      failed_label = "Failed to revert: ",
    })
  elseif action_key == "reset_hard" then
    utils.confirm_dangerous(" 󱄌 git reset --hard " .. hash .. "?", function()
      exec_async({ "git", "reset", "--hard", hash }, {
        notify = notify_opts,
        success_label = "Reset --hard to " .. hash,
        failed_label = "Failed to reset: ",
      })
    end)
  end
end

function M.git_log()
  get_recent_commits(50)(function(commits)
    if not commits then
      return
    end

    local items = {}

    for _, line in ipairs(commits) do
      table.insert(items, { text = line, _hash = line:match("^(%S+)") })
    end

    snacks.picker.pick({
      finder = function()
        return items
      end,
      format = function(item, _)
        local hash, rest = item.text:match("^(%S+)%s+(.*)$")

        return {
          { (hash or item.text) .. " ", "DiagnosticInfo" },
          { rest or "", "Normal" },
        }
      end,
      layout = custom_layout({
        title = { { "  Commit log ", "DiagnosticInfo" } },
        width = 0.8,
      }),
      confirm = function(picker, item)
        picker:close()

        if item and item._hash then
          vim.schedule(function()
            utils.action_menu(COMMIT_ACTIONS, item._hash, handle_commit_action, {
              title = "  Commit " .. item._hash,
              height = 0.4,
            })
          end)
        end
      end,
    })
  end)
end

return M
