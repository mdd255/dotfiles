-- gh accounts: cached logins, matching the gh login to git user.name, and account switching.
local exec = require("config.utils.exec")
local pickers = require("config.utils.picker")
local cache = require("config.cache")
local notify_opts = require("config.features.git.context").notify_opts
local GH_TTL_MS = 5 * 60 * 60 * 1000 -- 5h

local M = {}

local gh_accounts = cache.resource({
  name = "gh.accounts",
  label = "GitHub accounts",
  notify = notify_opts,
  ttl = GH_TTL_MS,
  fetch = function(callback)
    local function parse(out)
      local seen = {}
      local accounts = {}

      for line in out:gmatch("[^\r\n]+") do
        local account = line:match(" account (%S+) %(")

        if account and not seen[account] then
          seen[account] = true
          table.insert(accounts, account)
        end
      end

      if #accounts == 0 then
        return nil, "no accounts found"
      end

      return accounts
    end

    exec.query({ "gh", "auth", "status" }, { parse = parse }, callback)
  end,
})

local last_login

-- asking who gh is costs a request, so an answer that matched is trusted for a moment
local VERIFIED_MS = 10 * 1000
local verified = {} -- repo root -> when its account last matched; only good for `last_login`

--- Ask gh who it is. The only lookup there is: a login other than the last one seen, even one
--- switched to in a terminal, drops what was fetched under that one.
---@param callback fun(login: string, err?: string) "" when gh cannot say
local function ask_login(callback)
  exec.query({ "gh", "api", "user", "-q", ".login" }, {}, function(out, err)
    local login = out or ""

    if login ~= "" then
      local changed = last_login ~= nil and login ~= last_login
      last_login = login

      if changed then
        verified = {}
        cache.drop_account()
      end
    end

    callback(login, err)
  end)
end

local current_login = cache.resource({
  name = "gh.current_login",
  ttl = GH_TTL_MS,
  account = true,
  fetch = function(callback)
    ask_login(function(login)
      -- nil on failure so the short negative TTL applies instead of caching "" for GH_TTL_MS
      callback(login ~= "" and login or nil)
    end)
  end,
})

local fetch_current_login = current_login.get

---@param callback fun(name: string) "" when none is set
local function repo_git_user(root, callback)
  exec.query({ "git", "config", "user.name" }, { cwd = root }, function(name)
    callback(name or "")
  end)
end

---@param root string the repo whose git user counts
---@param callback fun()
---@param on_unusable? fun() called instead of `callback` when that account cannot be used
local function ensure_gh_account(root, callback, on_unusable)
  if verified[root] and cache.now() - verified[root] < VERIFIED_MS then
    callback()
    return
  end

  local function matched()
    verified[root] = cache.now()
    callback()
  end

  local function unusable(message, level)
    if on_unusable then
      message = message .. " — command not run"
    end

    Snacks.notify(message, { level = level or vim.log.levels.WARN, title = "gh auth" })

    local proceed = on_unusable or callback
    proceed()
  end

  repo_git_user(root, function(git_user)
    if git_user == "" then
      callback()
      return
    end

    ask_login(function(gh_user, err)
      if err then
        unusable("gh auth check failed: " .. err)
        return
      end

      if gh_user == git_user then
        matched()
        return
      end

      if gh_user == "" then
        unusable("gh auth check failed: no login")
        return
      end

      exec.run({ "gh", "auth", "switch", "--user", git_user }, { text = true }, function(switch_result)
        if switch_result.code ~= 0 then
          unusable(string.format("gh switch failed: '%s' not found", git_user))
          return
        end

        -- the switch is global: no repo trusted before it can be trusted now
        verified = {}

        -- gh auth switch can exit 0 without changing who API calls use
        -- (e.g. GH_TOKEN/GITHUB_TOKEN env var pins the account) so verify.
        ask_login(function(verified_user)
          if verified_user ~= git_user then
            unusable(
              string.format(
                "gh switch reported success but still authenticated as '%s' — check GH_TOKEN/GITHUB_TOKEN env var",
                verified_user ~= "" and verified_user or gh_user
              ),
              vim.log.levels.ERROR
            )
            return
          end

          Snacks.notify(
            string.format("gh: %s → %s", gh_user, git_user),
            { level = vim.log.levels.INFO, title = "gh auth" }
          )
          matched()
        end)
      end)
    end)
  end)
end

--- Run `callback`, which only reads GitHub, under the repo account. When that account cannot be
--- used, it runs anyway, after a warning.
---@param root string the repo whose git user counts
---@param callback fun()
function M.for_read(root, callback)
  ensure_gh_account(root, callback)
end

--- The same for `callback`, which changes GitHub: it is refused instead.
---@param root string
---@param callback fun()
---@param on_refused? fun()
function M.for_write(root, callback, on_refused)
  ensure_gh_account(root, callback, on_refused or function() end)
end

--- The gh login if already cached, else nil. Never waits: asks in the background for next time.
function M.known_login()
  local login = current_login.peek()

  if login == nil then
    fetch_current_login(function() end)
  end

  return login
end

--- Run `callback` only if gh already is the repo's git user (or none is set). Never switches.
---@param root string
---@param callback fun()
function M.when_matching(root, callback)
  repo_git_user(root, function(git_user)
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
  gh_accounts.load(function(accounts)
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
          on_success = function()
            verified = {}
            cache.drop_account()
          end,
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

return M
