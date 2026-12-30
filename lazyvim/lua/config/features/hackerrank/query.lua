-- Problem list path with the website's filters.
local M = {}

--- Every filter, in the order it is sent and shown. `form`: its field in the filter form, none for
--- one picked on its own key. `allowed`: the values the site fixes. `per_track`: values that differ
--- between tracks.
M.FILTERS = {
  { name = "status", allowed = { "solved", "unsolved" }, form = { label = "Status" } },
  { name = "skills", per_track = true },
  { name = "difficulty", allowed = { "easy", "medium", "hard" }, form = { label = "Difficulty", kind = "list" } },
  { name = "subdomains", per_track = true, form = { label = "Subdomain", kind = "list" } },
}

local function encode(value)
  return (value:gsub("[^%w%-%._~]", function(c)
    return ("%%%02X"):format(c:byte())
  end))
end

---@param filters { status?: string[], skills?: string[], difficulty?: string[], subdomains?: string[] }
function M.build(track, filters, offset, limit)
  local path = ("/tracks/%s/challenges?offset=%d&limit=%d"):format(encode(track), offset, limit)

  for _, filter in ipairs(M.FILTERS) do
    local name = filter.name

    for _, value in ipairs(filters[name] or {}) do
      path = path .. "&filters%5B" .. name .. "%5D%5B%5D=" .. encode(value)
    end
  end

  return path
end

return M
