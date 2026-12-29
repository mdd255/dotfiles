-- The problem picker, with the website's filters.
local api = require("config.features.hackerrank.api")
local hackerrank = require("config.features.hackerrank")
local query = require("config.features.hackerrank.query")

local M = {}

local LOADING = "hackerrank_loading"
local RANK = { Easy = 1, Medium = 2, Hard = 3, Advanced = 4, Expert = 5 }
local state_path = vim.fn.stdpath("data") .. "/hackerrank/state.json"

local DIFFICULTY_HL = { Easy = "DiagnosticOk", Medium = "DiagnosticWarn", Hard = "DiagnosticError" }

local FILTER_NAMES = { "status", "skills", "difficulty", "subdomains" }

local ALLOWED = {
  status = { "solved", "unsolved" },
  difficulty = { "easy", "medium", "hard" },
}

-- skill and subdomain choices per track, collected once per session
local collected = {}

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
  local filters = { skills = previous.skills }

  for _, name in ipairs({ "status", "difficulty", "subdomains" }) do
    for value in vim.gsplit((data[name] or ""):lower(), ",", { trimempty = true }) do
      if ALLOWED[name] and not vim.tbl_contains(ALLOWED[name], value) then
        return nil, ("Unknown %s: %s"):format(name, value)
      end

      filters[name] = filters[name] or {}
      table.insert(filters[name], value)
    end
  end

  return filters
end

function M.load_state(path)
  local state = { track = "algorithms", filters = { status = { "unsolved" } } }
  local ok, saved = pcall(function()
    return vim.json.decode(table.concat(vim.fn.readfile(path), "\n"))
  end)

  if ok and type(saved) == "table" and type(saved.track) == "string" then
    state.track = saved.track
    state.filters = type(saved.filters) == "table" and saved.filters or {}
  end

  return state
end

function M.save_state(path, state)
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  vim.fn.writefile({ vim.json.encode(state) }, path)
end

local function loaded()
  require("snacks").notifier.hide(LOADING)
end

local function report(err)
  loaded()
  hackerrank.report(err)
end

local function fetch(track, filters, offset, cb, on_error)
  api.request("GET", query.build(track, filters, offset, 100), nil, function(data, err)
    if not data then
      return (on_error or report)(err)
    end

    cb(data.models or {}, data.total or 0)
  end)
end

--- Every page, since the site cannot sort the way the list is shown. The first says how long a
--- page is and how many there are; the rest are asked for together.
local function fetch_all(track, filters, cb)
  fetch(track, filters, 0, function(first, total)
    local pages, offsets, failed = { first }, {}, false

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

      cb(all)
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
      end, function(err)
        -- one message for the lot; the count never reaches zero, so no partial list is shown
        if not failed then
          failed = true
          report(err)
        end
      end)
    end
  end)
end

--- Skills and subdomains are whatever the track's problems carry.
local function collect(track, cb)
  if collected[track] then
    return cb(collected[track])
  end

  fetch_all(track, {}, function(models)
    local seen = { skills = {}, subdomains = {} }

    for _, model in ipairs(models) do
      if type(model.skill) == "string" and model.skill ~= "" then
        seen.skills[model.skill] = model.skill
      end

      if model.track and model.track.slug then
        seen.subdomains[model.track.name or model.track.slug] = model.track.slug
      end
    end

    local choices = {}

    for name, values in pairs(seen) do
      choices[name] = {}

      for label, value in vim.spairs(values) do
        table.insert(choices[name], { label, value })
      end
    end

    collected[track] = choices
    cb(choices)
  end)
end

local function choose(title, entries, on_choice)
  local items = {}

  for _, entry in ipairs(entries) do
    items[#items + 1] = { text = entry[1], value = entry[2] }
  end

  require("config.utils.picker").menu_picker(items, function(item)
    on_choice(item.value)
  end, { title = title })
end

local function apply(state, filters)
  state.filters = filters
  M.save_state(state_path, state)
  M.open()
end

local function pick_skill(state)
  collect(state.track, function(choices)
    local entries = { { "All", false } }

    choose("Skill", vim.list_extend(entries, choices.skills), function(value)
      apply(state, vim.tbl_extend("force", state.filters, { skills = value and { value } or {} }))
    end)
  end)
end

local function filter_form(state)
  local function current(name)
    return table.concat(state.filters[name] or {}, ",")
  end

  require("config.utils.form").form({
    title = " HackerRank filters · " .. state.track .. " ",
    submit_label = "apply",
    fields = {
      { key = "status", label = "Status", value = current("status"), items = ALLOWED.status, hint = "all" },
      {
        key = "difficulty",
        label = "Difficulty",
        value = current("difficulty"),
        items = ALLOWED.difficulty,
        compact = true,
        hint = "all",
      },
      {
        key = "subdomains",
        label = "Subdomain",
        value = current("subdomains"),
        compact = true,
        hint = "all",
        items = function(cb)
          collect(state.track, function(choices)
            cb(vim.tbl_map(function(entry)
              return { word = entry[2], menu = entry[1] }
            end, choices.subdomains))
          end)
        end,
      },
    },
    on_submit = function(data)
      local filters, err = M.from_form(data, state.filters)

      if not filters then
        return hackerrank.report(err)
      end

      apply(state, filters)
    end,
  })
end

local function pick_track(state)
  local entries = vim.tbl_map(function(track)
    return { track, track }
  end, hackerrank.config.tracks)

  choose("Track", entries, function(track)
    -- skills and subdomains differ between tracks
    state.track = track
    apply(state, vim.tbl_extend("force", state.filters, { skills = {}, subdomains = {} }))
  end)
end

local function title(track, filters, count)
  local parts = { track }

  for _, name in ipairs(FILTER_NAMES) do
    vim.list_extend(parts, filters[name] or {})
  end

  return ("%s · %d"):format(table.concat(parts, " · "), count)
end

local function format(item)
  return {
    { item.solved and "✔ " or "  ", "DiagnosticOk" },
    { ("%-7s "):format(item.difficulty), DIFFICULTY_HL[item.difficulty] or "Comment" },
    { item.name },
    { ("  %s · %s"):format(item.subdomain, item.score or ""), "Comment" },
  }
end

local function show(state, filters, items)
  local keys, actions = {}, {}

  for _, entry in ipairs({
    { "<C-t>", "track", "Track", pick_track },
    { "<C-l>", "skill", "Skill", pick_skill },
    { "<C-f>", "filters", "Filters", filter_form },
  }) do
    local key, name, desc, run = unpack(entry)

    keys[key] = { name, mode = { "i", "n" }, desc = desc }
    actions[name] = function(picker)
      picker:close()
      vim.schedule(function()
        run(state)
      end)
    end
  end

  require("snacks").picker.pick({
    finder = function()
      return items
    end,
    format = format,
    -- the filter keys live in the picker, so it has to stay open with nothing in it
    show_empty = true,
    layout = require("config.utils.layout").custom_layout({
      title = title(state.track, filters, #items),
      width = 0.6,
      height = 0.6,
    }),
    actions = actions,
    win = { input = { keys = keys }, list = { keys = keys } },
    confirm = function(picker, item)
      picker:close()

      if item then
        vim.schedule(function()
          require("config.features.hackerrank.problem").open(item)
        end)
      end
    end,
  })
end

function M.open()
  local state = M.load_state(state_path)
  local filters = vim.deepcopy(state.filters)

  vim.notify("Loading problems...", vim.log.levels.INFO, { title = "HackerRank", id = LOADING, timeout = false })

  local function load()
    fetch_all(state.track, filters, function(models)
      loaded()
      show(state, filters, M.sort(M.items(models, state.track)))
    end)
  end

  -- logged out, the site finds nothing solved and ticks nothing, so say so instead
  if not api.has_session() then
    filters.status = nil
    return load()
  end

  api.request("GET", "/hackers/me", nil, function(me)
    if me and not me.model then
      filters.status = nil
      hackerrank.report("expired")
    end

    load()
  end)
end

return M
