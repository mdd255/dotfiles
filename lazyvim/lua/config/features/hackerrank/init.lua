-- HackerRank practice: the :HackerRank command and its settings.
local M = {}

M.config = {
  root = vim.fn.expand("~/hackerrank"),
  lang = "typescript",
  tracks = { "algorithms", "data-structures", "mathematics", "sql" },
}

function M.setup(opts)
  M.config = vim.tbl_extend("force", M.config, opts or {})
  -- a literal ~ would be written as a directory of that name
  M.config.root = vim.fs.normalize(M.config.root)
end

function M.notify(message, level)
  vim.notify(message, level or vim.log.levels.INFO, { title = "HackerRank" })
end

function M.report(err)
  M.notify(require("config.features.hackerrank.api").MESSAGES[err] or err, vim.log.levels.ERROR)
end

local function login()
  local api = require("config.features.hackerrank.api")
  local raw = vim.fn.inputsecret("_hrank_session cookie: ")

  if raw == "" then
    return
  end

  local cookie, err = api.clean_cookie(raw)

  if not cookie then
    return M.report(err)
  end

  api.request("GET", "/hackers/me", nil, function(data, request_err)
    if not data or not data.model then
      return M.report(request_err or "That cookie is not logged in")
    end

    api.save_session(cookie)
    M.notify("Logged in as " .. data.model.username)
  end, cookie)
end

M.actions = {
  login = login,
  list = function()
    require("config.features.hackerrank.list").open()
  end,
  run = function()
    require("config.features.hackerrank.judge").send("run")
  end,
  submit = function()
    require("config.features.hackerrank.judge").send("submit")
  end,
  language = function()
    require("config.features.hackerrank.problem").switch_language()
  end,
  account = function()
    require("config.features.hackerrank.account").open()
  end,
}

function M.command()
  vim.api.nvim_create_user_command("HackerRank", function(cmd)
    local action = M.actions[cmd.args]

    if not action then
      return M.notify("Usage: :HackerRank <login|list|run|submit|language|account>", vim.log.levels.WARN)
    end

    action()
  end, {
    nargs = "?",
    complete = function(lead)
      return vim.tbl_filter(function(name)
        return vim.startswith(name, lead)
      end, { "login", "list", "run", "submit", "language", "account" })
    end,
  })
end

return M
