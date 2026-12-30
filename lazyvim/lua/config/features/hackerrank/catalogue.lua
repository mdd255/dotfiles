-- The problem catalogue: what the site has, narrowed by the saved filters. No pickers here.
local api = require("config.features.hackerrank.api")
local cache = require("config.cache")
local hackerrank = require("config.features.hackerrank")
local query = require("config.features.hackerrank.query")

local M = {}

local RANK = { Easy = 1, Medium = 2, Hard = 3, Advanced = 4, Expert = 5 }
local state_path = vim.fn.stdpath("data") .. "/hackerrank/state.json"

function M.items(models, track)
  local out = {}

  for _, model in ipairs(models or {}) do
    local subdomain = model.track and model.track.slug or ""

    out[#out + 1] = {
      slug = model.slug,
      track = track,
      subdomain = subdomain,
      name = model.name,
      difficulty = model.difficulty_name or "",
      score = model.max_score,
      solved = model.solved == true,
      text = table.concat({ model.name, model.difficulty_name or "", subdomain }, " "),
    }
  end

  return out
end

--- Easiest first, then by name. Sorts in place.
function M.sort(items)
  table.sort(items, function(a, b)
    local first, second = RANK[a.difficulty] or 99, RANK[b.difficulty] or 99

    if first ~= second then
      return first < second
    end

    return (a.name or ""):lower() < (b.name or ""):lower()
  end)

  return items
end

--- The filter form's text as filters. `previous` keeps the ones the form does not show.
---@return table? filters, string? err
function M.from_form(data, previous)
  local filters = {}

  for _, filter in ipairs(query.FILTERS) do
    local name = filter.name

    if not filter.form then
      filters[name] = previous[name]
    else
      for value in vim.gsplit((data[name] or ""):lower(), ",", { trimempty = true }) do
        if filter.allowed and not vim.tbl_contains(filter.allowed, value) then
          return nil, ("Unknown %s: %s"):format(name, value)
        end

        filters[name] = filters[name] or {}
        table.insert(filters[name], value)
      end
    end
  end

  return filters
end

--- The tracks `filters` asks for: every one when none is picked.
function M.tracks(filters)
  local picked = filters.tracks or {}

  return #picked > 0 and picked or query.FILTERS[1].allowed
end

function M.state()
  -- problem solving, until another track is picked
  local state = { filters = { tracks = { "algorithms", "data-structures" }, status = { "unsolved" } } }

  local ok, saved = pcall(function()
    return vim.json.decode(table.concat(vim.fn.readfile(state_path), "\n"))
  end)

  if ok and type(saved) == "table" and type(saved.filters) == "table" then
    state.filters = saved.filters
    -- saved by the single track picker
    state.filters.tracks = state.filters.tracks or { saved.track }
  end

  return state
end

local function save(state)
  vim.fn.mkdir(vim.fs.dirname(state_path), "p")
  vim.fn.writefile({ vim.json.encode(state) }, state_path)
end

local function update(change)
  local state = M.state()
  change(state)
  save(state)
end

function M.set_filters(filters)
  local function sorted(of)
    local tracks = vim.list_slice(M.tracks(of))
    table.sort(tracks)

    return tracks
  end

  update(function(state)
    -- skills differ between tracks, so picked ones do not survive a change of tracks
    if not vim.deep_equal(sorted(state.filters), sorted(filters)) then
      for _, filter in ipairs(query.FILTERS) do
        if filter.per_track then
          filters[filter.name] = {}
        end
      end
    end

    state.filters = filters
  end)
end

---@param skill string|false false for all of them
function M.set_skill(skill)
  update(function(state)
    state.filters.skills = skill and { skill } or {}
  end)
end

local function fetch(track, filters, offset, cb, on_error)
  api.request("GET", query.build(track, filters, offset, 100), nil, function(data, err)
    if not data then
      return (on_error or hackerrank.report)(err)
    end

    cb(data.models or {}, data.total or 0)
  end)
end

--- Every page of every track, since the site cannot sort the way the list is shown. The first says how long a
--- page is and how many there are; the rest are asked for together. Any failed page is reported
--- once and ends in `on_fail`, never in a partial list. `cb` gets one list of models per track.
local function fetch_all(tracks, filters, cb, on_fail)
  local failed = false

  local function fail(err)
    if not failed then
      failed = true
      hackerrank.report(err)

      if on_fail then
        on_fail()
      end
    end
  end

  local function fetch_track(track, finish)
    fetch(track, filters, 0, function(first, total)
      local pages, offsets = { first }, {}

      if #first > 0 then
        for offset = #first, total - 1, #first do
          offsets[#offsets + 1] = offset
        end
      end

      -- counted before anything is sent, so an answer that comes at once cannot finish early
      local pending = #offsets

      local function done()
        local all = {}

        for _, models in ipairs(pages) do
          vim.list_extend(all, models)
        end

        finish(all)
      end

      if pending == 0 then
        return done()
      end

      for i, offset in ipairs(offsets) do
        fetch(track, filters, offset, function(models)
          pages[i + 1] = models
          pending = pending - 1

          if pending == 0 then
            done()
          end
        end, fail)
      end
    end, fail)
  end

  local found, waiting = {}, #tracks

  for i, track in ipairs(tracks) do
    fetch_track(track, function(models)
      found[i] = models
      waiting = waiting - 1

      if waiting == 0 then
        cb(found)
      end
    end)
  end
end

--- Skills are whatever the tracks' problems carry.
local function choices_of(found)
  local seen = {}

  for _, models in ipairs(found) do
    for _, model in ipairs(models) do
      if type(model.skill) == "string" and model.skill ~= "" then
        seen[model.skill] = model.skill
      end
    end
  end

  local choices = {}

  for label, value in vim.spairs(seen) do
    table.insert(choices, { label, value })
  end

  return { skills = choices }
end

M.choices = cache.resource({
  name = "hackerrank.choices",
  label = "filter choices",
  notify = { title = "HackerRank" },
  ttl = 60 * 60 * 1000,
  key = function(tracks)
    return table.concat(tracks, ",")
  end,
  fetch = function(callback, _, tracks)
    fetch_all(tracks, {}, function(found)
      callback(choices_of(found))
    end, function()
      callback(nil)
    end)
  end,
})

--- The problems matching `state`, with the filters that were really applied.
---@param cb fun(filters: table, problems: table[])
---@param on_fail fun() the cause is already reported
function M.load(state, cb, on_fail)
  local filters = vim.deepcopy(state.filters)

  local function load()
    local tracks = M.tracks(filters)

    fetch_all(tracks, filters, function(found)
      local problems = {}

      for i, models in ipairs(found) do
        vim.list_extend(problems, M.items(models, tracks[i]))
      end

      cb(filters, M.sort(problems))
    end, on_fail)
  end

  -- logged out, the site finds nothing solved and ticks nothing, so say so instead
  if not api.has_session() then
    filters.status = nil
    return load()
  end

  api.me(function(_, err)
    -- any other error says nothing about the session; loading reports it
    if err == "expired" then
      filters.status = nil
      hackerrank.report("expired")
    end

    load()
  end)
end

return M
