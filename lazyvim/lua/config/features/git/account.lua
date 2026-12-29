-- gh accounts: cached logins, matching the gh login to git user.name, and account switching.
local exec = require("config.utils.exec")
local pickers = require("config.utils.picker")
local cache = require("config.cache")
local shared = require("config.features.git.utils")
local notify_opts = shared.notify_opts
local GH_TTL_MS = shared.GH_TTL_MS

local M = {}

local gh_accounts = cache.resource({
  name = "gh.accounts",
  ttl = GH_TTL_MS,
  fetch = function(callback)
    exec.run({ "gh", "auth", "status" }, {}, function(result)
      if result.code ~= 0 then
        vim.notify(
          "Failed to get GitHub accounts: " .. (result.stderr or "unknown error"),
          vim.log.levels.ERROR,
          notify_opts
        )

        callback(nil)
        return
      end

      local seen = {}
      local accounts = {}

      for line in (result.stdout or ""):gmatch("[^\r\n]+") do
        local account = line:match(" account (%S+) %(")

        if account and not seen[account] then
          seen[account] = true
          table.insert(accounts, account)
        end
      end

      if #accounts == 0 then
        vim.notify("No GitHub accounts found", vim.log.levels.WARN, notify_opts)
        callback(nil)
        return
      end

      callback(accounts)
    end)
  end,
})

local current_login = cache.resource({
  name = "gh.current_login",
  ttl = GH_TTL_MS,
  account = true,
  fetch = function(callback)
    exec.run({ "gh", "api", "user", "-q", ".login" }, {}, function(result)
      -- nil on failure so the short negative TTL applies instead of caching "" for GH_TTL_MS
      local login = result.code == 0 and (result.stdout or ""):gsub("%s+", "") or nil
      callback(login)
    end)
  end,
})

local fetch_current_login = current_login.get

function M.ensure_gh_account(callback)
  exec.run({ "git", "config", "user.name" }, { text = true }, function(git_result)
    if git_result.code ~= 0 then
      callback()
      return
    end

    local git_user = vim.trim(git_result.stdout or "")

    if git_user == "" then
      callback()
      return
    end

    exec.run({ "gh", "api", "user", "-q", ".login" }, { text = true }, function(gh_result)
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

      exec.run({ "gh", "auth", "switch", "--user", git_user }, { text = true }, function(switch_result)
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
        exec.run({ "gh", "api", "user", "-q", ".login" }, { text = true }, function(verify_result)
          local verified_user = vim.trim(verify_result.stdout or "")

          if verify_result.code == 0 and verified_user == git_user then
            cache.drop_account()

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
end

--- Run `callback` only if gh already is the repo's git user (or none is set). Never switches.
function M.when_matching(callback)
  exec.run({ "git", "config", "user.name" }, { text = true }, function(git_result)
    local git_user = git_result.code == 0 and vim.trim(git_result.stdout or "") or ""

    if git_user == "" then
      callback()
      return
    end

    fetch_current_login(function(login)
      if login == git_user then
        callback()
      end
    end)
  end)
end

function M.switch_account()
  if not gh_accounts.is_cached() then
    vim.notify("Loading github accounts...", vim.log.levels.INFO, notify_opts)
  end

  gh_accounts.get(function(accounts)
    if not accounts then
      vim.notify("No GitHub account data (fetch failed, retry in a minute)", vim.log.levels.WARN, notify_opts)
      return
    end

    fetch_current_login(function(current_login)
      current_login = current_login or ""

      local filtered = vim.tbl_filter(function(account)
        return account ~= current_login
      end, accounts)

      if #filtered == 0 then
        vim.notify("No other GitHub accounts to switch to", vim.log.levels.INFO, notify_opts)
        return
      end

      local items = {}

      for _, account in ipairs(filtered) do
        table.insert(items, { text = account })
      end

      pickers.menu_picker(items, function(item)
        exec.exec_async({ "gh", "auth", "switch", "-u", item.text }, {
          notify = notify_opts,
          info_label = "Switching to " .. item.text .. "...",
          success_label = "Switched to " .. item.text,
          failed_label = "Failed to switch account: ",
          on_success = cache.drop_account,
        })
      end, {
        title = { { "  GH Account (" .. current_login .. ") ", "DiagnosticWarn" } },
        width = 0.3,
      })
    end)
  end)
end

function M.warm_cache()
  gh_accounts.get(function() end)
  fetch_current_login(function() end)
end

M.fetch_current_login = fetch_current_login

return M
