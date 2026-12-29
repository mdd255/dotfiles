-- The problem picker, with the website's filters.
local api = require("config.features.hackerrank.api")
local hackerrank = require("config.features.hackerrank")
local query = require("config.features.hackerrank.query")

local M = {}

local PAGE = 50
local state_path = vim.fn.stdpath("data") .. "/hackerrank/state.json"

local DIFFICULTY_HL = { Easy = "DiagnosticOk", Medium = "DiagnosticWarn", Hard = "DiagnosticError" }

local FILTERS = {
  { key = "<C-s>", name = "status", label = "Status" },
  { key = "<C-l>", name = "skills", label = "Skill" },
  { key = "<C-d>", name = "difficulty", label = "Difficulty" },
  { key = "<C-b>", name = "subdomains", label = "Subdomain" },
}

local FIXED = {
  status = { { "Solved", "solved" }, { "Unsolved", "unsolved" } },
  difficulty = { { "Easy", "easy" }, { "Medium", "medium" }, { "Hard", "hard" } },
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

function M.load_state(path)
  local state = { track = "algorithms", filters = {} }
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

local function fetch(track, filters, offset, limit, cb)
  api.request("GET", query.build(track, filters, offset, limit), nil, function(data, err)
    if not data then
      return hackerrank.report(err)
    end

    cb(data.models or {}, data.total or 0)
  end)
end

--- Skills and subdomains are whatever the track's problems carry.
local function collect(track, cb)
  if collected[track] then
    return cb(collected[track])
  end

  local seen = { skills = {}, subdomains = {} }

  local function page(offset)
    fetch(track, {}, offset, 100, function(models, total)
      for _, model in ipairs(models) do
        if type(model.skill) == "string" and model.skill ~= "" then
          seen.skills[model.skill] = model.skill
        end

        if model.track and model.track.slug then
          seen.subdomains[model.track.name or model.track.slug] = model.track.slug
        end
      end

      if #models > 0 and offset + #models < total then
        return page(offset + #models)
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

  hackerrank.notify("Loading filter choices...")
  page(0)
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

local function pick_filter(state, filter)
  if filter.name == "status" and not api.has_session() then
    return hackerrank.report("expired")
  end

  local function show(entries)
    local all = { { "All", false } }

    choose(filter.label, vim.list_extend(all, entries), function(value)
      state.filters[filter.name] = value and { value } or nil
      M.save_state(state_path, state)
      M.open()
    end)
  end

  if FIXED[filter.name] then
    return show(FIXED[filter.name])
  end

  collect(state.track, function(choices)
    show(choices[filter.name])
  end)
end

local function pick_track(state)
  local entries = vim.tbl_map(function(track)
    return { track, track }
  end, hackerrank.config.tracks)

  choose("Track", entries, function(track)
    -- skills and subdomains differ between tracks
    state.track, state.filters.skills, state.filters.subdomains = track, nil, nil
    M.save_state(state_path, state)
    M.open()
  end)
end

local function title(track, filters, shown, total)
  local parts = { track }

  for _, filter in ipairs(FILTERS) do
    vim.list_extend(parts, filters[filter.name] or {})
  end

  return ("%s · %d/%d"):format(table.concat(parts, " · "), shown, total)
end

local function format(item)
  return {
    { item.solved and "✔ " or "  ", "DiagnosticOk" },
    { ("%-7s "):format(item.difficulty), DIFFICULTY_HL[item.difficulty] or "Comment" },
    { item.name },
    { ("  %s · %s"):format(item.subdomain, item.score or ""), "Comment" },
  }
end

local function show(state, filters, items, total)
  local loading = false
  local keys = {
    ["<C-t>"] = { "track", mode = { "i", "n" }, desc = "Track" },
    ["<C-n>"] = { "next_page", mode = { "i", "n" }, desc = "Next page" },
  }
  local actions = {
    track = function(picker)
      picker:close()
      vim.schedule(function()
        pick_track(state)
      end)
    end,
    next_page = function(picker)
      if loading or #items >= total then
        return
      end

      loading = true
      fetch(state.track, filters, #items, PAGE, function(models, new_total)
        loading, total = false, new_total
        vim.list_extend(items, M.items(models, state.track))
        picker:refresh()
      end)
    end,
  }

  for _, filter in ipairs(FILTERS) do
    keys[filter.key] = { filter.name, mode = { "i", "n" }, desc = filter.label }
    actions[filter.name] = function(picker)
      picker:close()
      vim.schedule(function()
        pick_filter(state, filter)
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
      title = title(state.track, filters, #items, total),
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

  local function load()
    fetch(state.track, filters, 0, PAGE, function(models, total)
      show(state, filters, M.items(models, state.track), total)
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
