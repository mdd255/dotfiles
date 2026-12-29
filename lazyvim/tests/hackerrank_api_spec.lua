-- Run from lazyvim/: nvim --headless -u NONE -l tests/hackerrank_api_spec.lua
package.path = "lua/?.lua;lua/?/init.lua;" .. package.path

local api = require("config.features.hackerrank.api")

assert(api.clean_cookie("Cookie: _hrank_session=abc; x=1\n") == "_hrank_session=abc; x=1")
assert(api.clean_cookie('"abc"') == "_hrank_session=abc")
assert(api.clean_cookie("abc==") == "_hrank_session=abc==")
assert(api.clean_cookie("a\nb") == nil and api.clean_cookie('a"b') == nil and api.clean_cookie("") == nil)

assert(select(2, api.decode(401, "{}")) == "expired")
assert(select(2, api.decode(403, "<html>Just a moment...</html>")) == "blocked")
assert(select(2, api.decode(200, "<html></html>")) == "blocked")
assert(select(2, api.decode(404, "<html></html>")) == "http 404")
assert(select(2, api.decode(500, "{}")) == "http 500")
assert(api.decode(200, '{"model":1}').model == 1)
local anon = table.concat(vim.fn.readfile("tests/fixtures/hackerrank/auth_anon.json"), "\n")
assert(api.decode(200, anon).model == nil)

-- the cookie and token reach curl on stdin only
api.session_path = vim.fn.tempname() .. "/session"
assert(api.has_session() == false)
api.save_session("_hrank_session=SECRET")
assert(api.has_session() and vim.uv.fs_stat(api.session_path).mode % 512 == 384)

local urls, me = {}, '{"model":{"username":"u"}}'
vim.system = function(argv, opts, on_exit)
  assert(not table.concat(argv, " "):find("SECRET", 1, true) and not table.concat(argv, " "):find("TOKEN", 1, true))
  local url = opts.stdin:match('url = "([^"]+)"')
  urls[#urls + 1] = url
  local body = url:find("/hackers/me") and me or url:find("prefetch") and '{"_csrf_token":"TOKEN"}' or '{"model":{"id":7}}'
  on_exit({ code = 0, stdout = body .. "\n200", stderr = "" })
end

local function post()
  local data, err, done
  api.request("POST", "/challenges/a/submissions", { code = "x" }, function(d, e)
    data, err, done = d, e, true
  end)
  vim.wait(500, function()
    return done
  end)
  return data, err
end

assert(post().model.id == 7)
assert(urls[#urls] == "https://www.hackerrank.com/rest/contests/master/challenges/a/submissions")
assert(urls[#urls - 1] == "https://www.hackerrank.com/prefetch_data?contest_slug=master")

-- a logged out session stops before anything is sent
urls, me = {}, anon
assert(select(2, post()) == "expired" and #urls == 1)
