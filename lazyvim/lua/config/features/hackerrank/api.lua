-- curl against HackerRank's web endpoints. The cookie and CSRF token go in on stdin, never in argv.
local exec = require("config.utils.exec")

local M = {}

local SITE = "https://www.hackerrank.com"
local CONTEST = "/rest/contests/master"
local AGENT = "Mozilla/5.0 (X11; Linux x86_64)"

---@return string url  the problem's page on the site
function M.problem_url(slug)
  return ("%s/challenges/%s/problem"):format(SITE, slug)
end

M.session_path = vim.fn.stdpath("data") .. "/hackerrank/session"

M.MESSAGES = {
  expired = "Session expired. Run :HackerRank login",
  blocked = "HackerRank blocked the request",
}

---@return string? cookie, string? err
function M.clean_cookie(raw)
  local function unquote(text)
    return vim.trim((text:gsub([[^["'](.*)["']$]], "%1")))
  end

  -- the quotes may wrap the header name too
  local cookie = unquote(vim.trim(raw or ""))
  cookie = unquote((cookie:gsub("^[Cc][Oo][Oo][Kk][Ii][Ee]:%s*", "")))

  if cookie == "" or cookie:find('[\r\n"\\]') then
    return nil, "That is not a session cookie"
  end

  -- a bare value, which may end in base64 padding
  if not cookie:find("^[%w_%-]+=[^=]") then
    cookie = "_hrank_session=" .. cookie
  end

  return cookie
end

---@return table? data, string? err  "expired", "blocked", or "http <n>"
function M.decode(status, body)
  if status == 401 then
    return nil, "expired"
  end

  local ok, data = pcall(vim.json.decode, body, { luanil = { object = true, array = true } })
  local success = status >= 200 and status < 300

  if not ok or type(data) ~= "table" then
    local blocked = success or status == 403 or status == 429 or status == 503
    return nil, blocked and "blocked" or ("http " .. status)
  end

  if status == 403 then
    return nil, "expired"
  end

  if not success then
    return nil, "http " .. status
  end

  return data
end

local function read_session()
  local file = io.open(M.session_path, "r")

  if not file then
    return nil
  end

  local raw = file:read("*a")
  file:close()

  return (M.clean_cookie(raw))
end

function M.has_session()
  return read_session() ~= nil
end

function M.save_session(cookie)
  vim.fn.mkdir(vim.fs.dirname(M.session_path), "p", "0700")

  local fd = assert(vim.uv.fs_open(M.session_path, "w", 384))
  vim.uv.fs_chmod(M.session_path, 384)
  assert(vim.uv.fs_write(fd, cookie .. "\n"))
  vim.uv.fs_close(fd)
end

local function curl(method, path, cookie, token, body, cb)
  local root = path:find("^/rest/") or path:find("^/prefetch_data")
  local config = {
    ('url = "%s%s"'):format(SITE, root and path or (CONTEST .. path)),
    ('request = "%s"'):format(method),
    ('user-agent = "%s"'):format(AGENT),
  }
  local argv = { "curl", "-sS", "--compressed", "--max-time", "30", "-K", "-", "-w", "\n%{http_code}" }
  local body_file

  if cookie then
    config[#config + 1] = ('header = "Cookie: %s"'):format(cookie)
  end

  if token then
    config[#config + 1] = ('header = "X-CSRF-Token: %s"'):format(token)
  end

  if body then
    body_file = vim.fn.tempname()
    vim.fn.writefile({ vim.json.encode(body) }, body_file)
    vim.list_extend(argv, { "-H", "Content-Type: application/json", "--data-binary", "@" .. body_file })
  end

  local function split(out)
    local text, status = out:match("^(.*)\n(%d+)$")

    if not text then
      return nil, "no HTTP status in the answer"
    end

    return { text = text, status = tonumber(status) }
  end

  exec.query(argv, { stdin = table.concat(config, "\n") .. "\n", parse = split }, function(answer, err)
    if body_file then
      os.remove(body_file)
    end

    if not answer then
      return cb(nil, "network: " .. err)
    end

    cb(M.decode(answer.status, answer.text))
  end)
end

-- most answers wrap what was asked for in `model`; without one there is nothing to use
local function unwrap(missing, cb)
  return function(data, err)
    if not data or not data.model then
      return cb(nil, err or missing)
    end

    cb(data.model)
  end
end

--- A path under /rest/ or /prefetch_data is taken from the site root, others from the contest.
--- Anything but a GET first checks the session, then fetches a CSRF token.
---@param cb fun(data?: table, err?: string)  runs on the main loop
---@param cookie? string  instead of the saved one
function M.request(method, path, body, cb, cookie)
  cookie = cookie or read_session()

  if method == "GET" then
    return curl(method, path, cookie, nil, body, cb)
  end

  local check = unwrap("expired", function(me, me_err)
    if not me then
      return cb(nil, me_err)
    end

    curl("GET", "/prefetch_data?contest_slug=master", cookie, nil, nil, function(data, err)
      if not data then
        return cb(nil, err)
      end

      curl(method, path, cookie, data._csrf_token, body, cb)
    end)
  end)

  curl("GET", "/hackers/me", cookie, nil, nil, check)
end

--- Like `request`, for answers that wrap the result in `model`.
---@param missing string the error when the site answers without one
---@param cb fun(model?: table, err?: string)
function M.model(method, path, body, missing, cb, cookie)
  M.request(method, path, body, unwrap(missing, cb), cookie)
end

--- Who is logged in. "expired" when the site answers but nobody is.
---@param cb fun(user?: table, err?: string)
function M.me(cb, cookie)
  M.model("GET", "/hackers/me", nil, "expired", cb, cookie)
end

return M
