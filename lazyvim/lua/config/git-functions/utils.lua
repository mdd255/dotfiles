-- Shared helpers for git.lua and gh.lua: notify options, current-branch cache,
-- branch listing/picker, SSH passphrase handling, the gh login cache and gh account switching.
local utils = require("config.utils")
local float_input = utils.float_input
local cache = require("config.cache")

local M = {}

local function format_branch(item, current_branch)
  if current_branch and item.text == current_branch then
    return { { item.text, "DiagnosticOk" } }
  end

  local is_main = item.text == "main" or item.text == "master"
  return { { item.text, is_main and "DiagnosticWarn" or "Function" } }
end

local notify_opts = utils.notifier(" Git")

local GH_TTL_MS = 5 * 60 * 60 * 1000
local BRANCH_TTL_MS = 5 * 60 * 1000

local fetch_current_login = cache.wrap("gh.current_login", GH_TTL_MS, function(callback)
  utils.run({ "gh", "api", "user", "-q", ".login" }, {}, function(result)
    local login = result.code == 0 and result.stdout:gsub("%s+", "") or ""
    callback(login)
  end)
end)

local fetch_current_branch_cached = cache.wrap("git.current_branch", BRANCH_TTL_MS, function(callback)
  utils.run({ "git", "branch", "--show-current" }, {}, function(result)
    callback(result.code == 0 and vim.trim(result.stdout or "") or "")
  end)
end)

local function fetch_current_branch(callback)
  fetch_current_branch_cached(function(branch)
    callback(branch or "")
  end)
end

local function invalidate_current_branch()
  cache.invalidate("git.current_branch")
end

vim.api.nvim_create_autocmd({ "DirChanged", "FocusGained" }, {
  group = vim.api.nvim_create_augroup("GitCurrentBranchCache", { clear = true }),
  callback = invalidate_current_branch,
})

local function ssh_agent_has_key(callback)
  if (vim.env.SSH_AUTH_SOCK or "") == "" then
    callback(false)
    return
  end

  local ok, proc = pcall(vim.system, { "ssh-add", "-l" }, {}, function(result)
    vim.schedule(function()
      callback(result.code == 0)
    end)
  end)

  if not ok or not proc then
    callback(false)
  end
end

local function prompt_ssh_passphrase(fn)
  float_input("  SSH passphrase ", { secret = true, border_hl = "FloatBorder" }, function(passphrase)
    if passphrase == "" then
      fn(nil, function() end)
      return
    end

    local runtime_dir = vim.env.XDG_RUNTIME_DIR
    local tmp
    if runtime_dir and runtime_dir ~= "" then
      tmp = ("%s/nvim-askpass-%d-%d.sh"):format(runtime_dir, vim.fn.getpid(), os.time())
    else
      tmp = vim.fn.tempname() .. ".sh"
    end
    local uv = vim.uv or vim.loop
    -- "wx": fail if path exists, so a planted symlink cannot capture the passphrase
    local fd = uv.fs_open(tmp, "wx", tonumber("700", 8))

    if not fd then
      vim.notify("Failed to create SSH askpass script", vim.log.levels.ERROR, notify_opts)
      fn(nil, function() end)
      return
    end

    local safe = passphrase:gsub("'", "'\\''")
    uv.fs_write(fd, "#!/bin/sh\nprintf '%s\\n' '" .. safe .. "'\n")
    uv.fs_close(fd)

    local env = { SSH_ASKPASS = tmp, SSH_ASKPASS_REQUIRE = "force", DISPLAY = vim.env.DISPLAY or ":0" }

    local cleanup = function()
      os.remove(tmp)
    end

    fn(env, cleanup)
  end)
end

-- Use cached agent key when loaded; prompt only when agent has no identity.
local function with_ssh_passphrase(fn)
  ssh_agent_has_key(function(cached)
    if cached then
      fn(nil, function() end)
    else
      prompt_ssh_passphrase(fn)
    end
  end)
end

local function get_branches(exclude_current, unique)
  return function(callback)
    utils.run({ "git", "branch", "-a", "--sort=-committerdate" }, {}, function(result)
      if result.code ~= 0 then
        vim.notify("Failed to get branches", vim.log.levels.ERROR, notify_opts)
        callback(nil)
        return
      end

      local branches = {}
      local seen = {}
      local current_branch = nil
      local worktree_set = {}

      for line in result.stdout:gmatch("[^\r\n]+") do
        if line:match("^%*") then
          current_branch = line:gsub("^%s*%*%s*", ""):gsub("^remotes/origin/", "")
        end

        if line:match("^%+") then
          local wt = line:gsub("^%s*%+%s*", ""):gsub("^remotes/origin/", "")
          worktree_set[wt] = true
        end

        local branch = line:gsub("^%s*[%*%+]?%s*", ""):gsub("^remotes/origin/", "")

        local should_include = branch ~= ""
          and not branch:match("HEAD")
          and (not exclude_current or branch ~= current_branch)
          and (not unique or not seen[branch])

        if should_include then
          table.insert(branches, branch)

          if unique then
            seen[branch] = true
          end
        end
      end

      callback(branches, worktree_set)
    end)
  end
end

local function branch_picker(opts)
  fetch_current_branch(function(current_branch)
    fetch_current_login(function(current_login)
      get_branches(opts.exclude_current, true)(function(branches, worktree_set)
        if not branches then
          return
        end

        local items = {}

        for _, branch in ipairs(branches) do
          table.insert(items, { text = branch, _in_worktree = worktree_set and worktree_set[branch] })
        end

        local title = { { opts.title, opts.title_hl or "DiagnosticInfo" } }

        if current_login and current_login ~= "" then
          table.insert(title, { "\u{00A0}(" .. current_login .. ")", "Comment" })
        end

        utils.menu_picker(items, function(item)
          opts.on_confirm(item.text)
        end, {
          title = title,
          width = 0.55,
          format = function(item, _)
            if opts.format then
              return opts.format(item, current_branch)
            end

            local chunks = format_branch(item, current_branch)

            if item._in_worktree then
              table.insert(chunks, { "  worktree", "Comment" })
            end

            return chunks
          end,
        })
      end)
    end)
  end)
end

local function ensure_gh_account(callback)
  vim.system({ "git", "config", "user.name" }, { text = true }, function(git_result)
    if git_result.code ~= 0 then
      vim.schedule(callback)
      return
    end

    local git_user = vim.trim(git_result.stdout or "")

    if git_user == "" then
      vim.schedule(callback)
      return
    end

    M.run({ "gh", "api", "user", "-q", ".login" }, { text = true }, function(gh_result)
      if gh_result.code ~= 0 then
        Snacks.notify(
          "gh auth check failed, skipping account switch: " .. vim.trim(gh_result.stderr or ""),
          { level = vim.log.levels.WARN, title = "gh auth" }
        )
        callback()
        return
      end

      local gh_user = vim.trim(gh_result.stdout or "")

      if gh_user == "" or gh_user == git_user then
        callback()
        return
      end

      vim.system({ "gh", "auth", "switch", "--user", git_user }, { text = true }, function(switch_result)
        vim.schedule(function()
          if switch_result.code ~= 0 then
            Snacks.notify(
              string.format("gh switch failed: '%s' not found", git_user),
              { level = vim.log.levels.WARN, title = "gh auth" }
            )
            callback()
            return
          end

          -- gh auth switch can exit 0 without changing who API calls use
          -- (e.g. GH_TOKEN/GITHUB_TOKEN env var pins the account) so verify.
          vim.system({ "gh", "api", "user", "-q", ".login" }, { text = true }, function(verify_result)
            vim.schedule(function()
              local verified_user = vim.trim(verify_result.stdout or "")

              if verify_result.code == 0 and verified_user == git_user then
                cache.invalidate({ "gh.current_login" })
                cache.invalidate_pattern("gh.prs")
                cache.invalidate_pattern("gh.collaborators")

                Snacks.notify(
                  string.format("gh: %s → %s", gh_user, git_user),
                  { level = vim.log.levels.INFO, title = "gh auth" }
                )
              else
                Snacks.notify(
                  string.format(
                    "gh switch reported success but still authenticated as '%s' — check GH_TOKEN/GITHUB_TOKEN env var",
                    verified_user ~= "" and verified_user or gh_user
                  ),
                  { level = vim.log.levels.ERROR, title = "gh auth" }
                )
              end

              callback()
            end)
          end)
        end)
      end)
    end)
  end)
end

M.notify_opts = notify_opts
M.GH_TTL_MS = GH_TTL_MS
M.fetch_current_branch = fetch_current_branch
M.invalidate_current_branch = invalidate_current_branch
M.fetch_current_login = fetch_current_login
M.with_ssh_passphrase = with_ssh_passphrase
M.get_branches = get_branches
M.branch_picker = branch_picker
M.ensure_gh_account = ensure_gh_account

return M
