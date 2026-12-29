local input = require("config.utils.input")
local layout = require("config.utils.layout")

local M = {}

function M.parse_json_lines(stdout)
  local out = {}
  local skipped = 0

  for line in (stdout or ""):gmatch("[^\r\n]+") do
    local ok, data = pcall(vim.json.decode, line)

    if ok and data then
      out[#out + 1] = data
    else
      skipped = skipped + 1
    end
  end

  if skipped > 0 then
    vim.notify(skipped .. " malformed JSON line(s) skipped", vim.log.levels.DEBUG, { title = "parse_json_lines" })
  end

  return out
end

function M.picker_selection(picker)
  local selected = picker:selected()

  if #selected == 0 then
    local item = picker:current()

    if item then
      selected = { item }
    end
  end

  return selected
end

local function menu_default_format(item)
  return { { item.text, item.hl or input.HL.text } }
end

-- the choice is handed on only once the picker is gone, so that it can open another
local function close_then(picker, on_choice, choice)
  picker:close()

  if choice then
    vim.schedule(function()
      on_choice(choice)
    end)
  end
end

local function select_and_clear(picker)
  picker.list:select()
  vim.api.nvim_buf_set_lines(picker.input.win.buf, 0, -1, false, { "" })
end

-- Turns pick opts into a multi-select: <Tab> marks and clears the query, confirm hands on
-- every marked item, else the highlighted one, once the picker has closed.
local function multi_select(pick, on_choice)
  pick.multi = { "confirm" }
  pick.actions = vim.tbl_extend("keep", pick.actions or {}, { select_and_clear = select_and_clear })
  pick.win = vim.tbl_deep_extend("keep", pick.win or {}, {
    input = { keys = { ["<Tab>"] = { "select_and_clear", mode = { "i", "n" } } } },
  })

  pick.confirm = function(picker)
    local selected = M.picker_selection(picker)
    close_then(picker, on_choice, #selected > 0 and selected or nil)
  end

  return pick
end

--- `opts.multi` hands `on_confirm` a list; `opts.layout` replaces the menu layout as is.
function M.menu_picker(items, on_confirm, opts)
  opts = opts or {}

  local confirm = opts.confirm or function(picker, item)
    close_then(picker, on_confirm, item)
  end

  local pick = {
    finder = opts.finder or function()
      return items
    end,

    format = opts.format or menu_default_format,

    preview = opts.preview,
    actions = opts.actions,
    win = opts.win,

    layout = layout.custom_layout(opts.layout or {
      title = opts.title or "󱇬 Picker",
      width = opts.width or 0.3,
      height = opts.height or 0.4,
      preview = opts.show_preview,
      preview_ratio = opts.preview_ratio,
      fullscreen = opts.fullscreen,
    }),

    confirm = confirm,
  }

  require("snacks").picker.pick(opts.multi and multi_select(pick, on_confirm) or pick)
end

--- Menu of actions. An item with `run` handles itself; otherwise its `key` goes to
--- `handler`, either fun(key, ctx) or a table { [key] = fun(ctx) }.
---@param actions table[]
---@param ctx any
---@param handler? fun(key: string, ctx: any)|table<string, fun(ctx: any)>
---@param opts? table  menu_picker opts
function M.action_menu(actions, ctx, handler, opts)
  M.menu_picker(actions, function(item)
    if item.run then
      item.run(ctx)
    elseif type(handler) == "function" then
      handler(item.key, ctx)
    elseif handler[item.key] then
      handler[item.key](ctx)
    end
  end, opts)
end

--- Picker over a cached resource: loading and failure messages, a filter remembered
--- for the session, refresh, and handing on the choice once the picker has closed.
---@class CachedPickerSpec
---@field name string plural noun used in messages
---@field notify table vim.notify opts
---@field resource CacheResource
---@field filters? table[] each has a `name` and is passed to the resource as its variant
---@field title string the filter name is appended
---@field layout table custom_layout opts, without the title
---@field items fun(data: any): table[]
---@field format fun(item: table, picker: any): table
---@field multi? boolean hand on every selected item instead of the current one
---@field on_confirm fun(choice: any)

---@param spec CachedPickerSpec
---@return fun() open
function M.cached_picker(spec)
  local filter_idx = 1

  local function open()
    local filter = spec.filters and spec.filters[filter_idx]

    local function load(on_data)
      if not spec.resource.is_cached(filter) then
        vim.notify("Loading " .. spec.name .. "...", vim.log.levels.INFO, spec.notify)
      end

      spec.resource.get(function(data)
        if not data then
          -- failed fetches are negatively cached for 60s, so say so instead of silently returning
          vim.notify("No data (fetch failed, retry in up to 60s)", vim.log.levels.WARN, spec.notify)
          return
        end

        on_data(data)
      end, filter)
    end

    load(function(data)
      local items = spec.items(data)
      local keys = { ["<C-k>"] = { "refresh", mode = { "i", "n" }, desc = "Refresh " .. spec.name } }

      if spec.filters then
        keys["<C-o>"] = { "cycle_filter", mode = { "i", "n" }, desc = "Cycle filter" }
      end

      local title = filter and (spec.title .. " · " .. filter.name) or spec.title

      local pick = {
        finder = function()
          return items
        end,
        format = spec.format,
        preview = "preview",
        layout = layout.custom_layout(
          vim.tbl_extend("error", { title = { { title, "DiagnosticInfo" } } }, spec.layout)
        ),
        actions = {
          cycle_filter = spec.filters and function(picker)
            filter_idx = filter_idx % #spec.filters + 1
            picker:close()
            vim.schedule(open)
          end or nil,
          refresh = function(picker)
            spec.resource.drop()
            load(function(new_data)
              items = spec.items(new_data)
              picker:refresh()
            end)
          end,
        },
        win = { input = { keys = keys } },
        confirm = function(picker, item)
          close_then(picker, spec.on_confirm, item)
        end,
      }

      require("snacks").picker.pick(spec.multi and multi_select(pick, spec.on_confirm) or pick)
    end)
  end

  return open
end

return M
