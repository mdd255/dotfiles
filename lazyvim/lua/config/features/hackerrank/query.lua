-- Problem list path with the website's filters.
local M = {}

local ORDER = { "status", "skills", "difficulty", "subdomains" }

local function encode(value)
  return (value:gsub("[^%w%-%._~]", function(c)
    return ("%%%02X"):format(c:byte())
  end))
end

---@param filters { status?: string[], skills?: string[], difficulty?: string[], subdomains?: string[] }
function M.build(track, filters, offset, limit)
  local path = ("/tracks/%s/challenges?offset=%d&limit=%d"):format(encode(track), offset, limit)

  for _, name in ipairs(ORDER) do
    for _, value in ipairs(filters[name] or {}) do
      path = path .. "&filters%5B" .. name .. "%5D%5B%5D=" .. encode(value)
    end
  end

  return path
end

return M
