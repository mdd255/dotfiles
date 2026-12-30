-- The problem picker, with the website's filters.
local catalogue = require("config.features.hackerrank.catalogue")
local hackerrank = require("config.features.hackerrank")
local pickers = require("config.utils.picker")
local item_source = require("config.utils.item_source")
local query = require("config.features.hackerrank.query")

local M = {}

local DIFFICULTY_HL = { Easy = "DiagnosticOk", Medium = "DiagnosticWarn", Hard = "DiagnosticError" }

local function choose(title, entries, on_choice, reopen)
  local items = {}

  for _, entry in ipairs(entries) do
    items[#items + 1] = { text = entry[1], value = entry[2] }
  end

  require("config.utils.picker").menu_picker(items, function(item)
    on_choice(item.value)
  end, { title = title, on_cancel = reopen })
end

--- Make one change to the saved filters, then show what they match.
local function apply(change, value, reopen)
  change(value)
  reopen()
end

local function pick_skill(state, reopen)
  catalogue.choices.load(function(choices)
    local entries = { { "All", false } }

    choose("Skill", vim.list_extend(entries, choices.skills), function(value)
      apply(catalogue.set_skill, value, reopen)
    end, reopen)
  end, state.track, reopen)
end

local function filter_form(state, reopen)
  -- what a filter the site does not fix offers
  local sources = {
    subdomains = item_source.cached(catalogue.choices, function(choices)
      return vim.tbl_map(function(entry)
        return { word = entry[2], menu = entry[1] }
      end, choices.subdomains)
    end, state.track),
  }
  local fields = {}

  for _, filter in ipairs(query.FILTERS) do
    if filter.form then
      fields[#fields + 1] = vim.tbl_extend("error", filter.form, {
        key = filter.name,
        value = table.concat(state.filters[filter.name] or {}, ","),
        items = filter.allowed or sources[filter.name],
        hint = "all",
      })
    end
  end

  require("config.utils.form").form({
    title = " HackerRank filters · " .. state.track .. " ",
    submit_label = "apply",
    fields = fields,
    on_cancel = reopen,
    on_submit = function(data)
      local filters, err = catalogue.from_form(data, state.filters)

      if not filters then
        hackerrank.report(err)
        return reopen()
      end

      apply(catalogue.set_filters, filters, reopen)
    end,
  })
end

local function pick_track(_, reopen)
  local entries = vim.tbl_map(function(track)
    return { track, track }
  end, hackerrank.config.tracks)

  choose("Track", entries, function(track)
    apply(catalogue.set_track, track, reopen)
  end, reopen)
end

local function title(track, filters, count)
  local parts = { track }

  for _, filter in ipairs(query.FILTERS) do
    vim.list_extend(parts, filters[filter.name] or {})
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

local keys = {}

for _, entry in ipairs({
  { "<C-t>", "Track", pick_track },
  { "<C-l>", "Skill", pick_skill },
  { "<C-f>", "Filters", filter_form },
}) do
  local key, desc, run = unpack(entry)

  table.insert(keys, {
    key,
    desc = desc,
    run = function(reopen)
      run(catalogue.state(), reopen)
    end,
  })
end

M.open = pickers.resource_list({
  name = "problems",
  notify = { title = "HackerRank" },
  loading = "Loading problems...",
  source = {
    load = function(_, on_data, on_fail)
      local state = catalogue.state()

      catalogue.load(state, function(filters, problems)
        on_data({ track = state.track, filters = filters, problems = problems })
      end, on_fail)
    end,
  },
  title = function(data)
    return title(data.track, data.filters, #data.problems)
  end,
  layout = { width = 0.6, height = 0.6 },
  keys = keys,
  items = function(data)
    return data.problems
  end,
  format = format,
  on_confirm = function(item)
    require("config.features.hackerrank.problem").open(item)
  end,
})

return M
