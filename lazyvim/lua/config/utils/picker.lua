local input = require("config.utils.input")
local layout = require("config.utils.layout")
local cache = require("config.cache")

local M = {}

local function picker_selection(picker)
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
    local selected = picker_selection(picker)
    close_then(picker, on_choice, #selected > 0 and selected or nil)
  end

  return pick
end

--- `opts.multi` hands `on_confirm` a list. `opts.on_cancel` hears of a close without a choice. The size is stated by `title`, `width`, `height`,
--- `show_preview`, `preview_ratio` and `fullscreen`; `preview` is the previewer.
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

    layout = layout.custom_layout({
      title = opts.title or "󱇬 Picker",
      width = opts.width or 0.3,
      height = opts.height or 0.4,
      preview = opts.show_preview,
      preview_ratio = opts.preview_ratio,
      fullscreen = opts.fullscreen,
    }),

    confirm = confirm,
  }

  if opts.multi then
    pick = multi_select(pick, on_confirm)
  end

  if opts.on_cancel then
    local chose, choose = false, pick.confirm

    pick.confirm = function(picker, item)
      -- marked items are a choice even with nothing under the cursor
      chose = item ~= nil or (opts.multi and #picker:selected() > 0)
      choose(picker, item)
    end

    pick.on_close = function()
      if not chose then
        -- twice: snacks queues the teardown of its windows after this is called
        vim.schedule(function()
          vim.schedule(opts.on_cancel)
        end)
      end
    end
  end

  require("snacks").picker.pick(pick)
end

--- Menu of actions: the chosen one is run with `ctx`.
---@param actions { text: string, run: fun(ctx: any) }[]
---@param opts? table  menu_picker opts
function M.action_menu(actions, ctx, opts)
  M.menu_picker(actions, function(item)
    item.run(ctx)
  end, opts)
end

--- Picker over loaded items: loading message, a filter remembered for the session,
--- refresh, the caller's own keys, and handing on the choice once the picker has closed.
--- A source with `bind` is bound afresh each time the list is opened, and the result is what is used.
---@class ResourceSource
---@field load fun(filter?: table, on_data: fun(data: any), on_fail: fun())
---@field refresh? fun() forget what was loaded, before loading it again
---@field rereads? boolean `load` reads afresh each time, so there is nothing to forget
--- A source with neither has no refresh key.

---@class ResourceFilterForm
---@field title string
---@field fields fun(): table[] form fields, holding the current values
---@field submit fun(data: table): boolean?, string? applies them, or says why not
---@field values fun(data: any): string[] what the shown list is filtered by
---@field narrow? fun(filter?: table): table? what the source is asked for
---@field keep? fun(item: table): boolean whether a loaded item is shown
---@field reset? fun(): boolean? forget the values, after a load they made fail; true if there were any
---@field bind? fun(): ResourceFilterForm the form for where Neovim is now, taken when the list is opened

---@class ResourceListSpec
---@field name string plural noun used in messages
---@field notify table vim.notify opts
---@field source ResourceSource
---@field loading? string shown until the source answers, for a source that does not say so itself
---@field filters? table[] each has a `name` and is passed to the source
---@field filter_form? ResourceFilterForm filters typed into a form, behind their own key
---@field title string|fun(data: any, shown: table[]): string|table a string gets the filter name appended; either gets the form's values
---@field layout table custom_layout opts, without the title
---@field keys? { [1]: string, desc: string, run: fun(reopen: fun()) }[] each closes the list, then runs
---@field items fun(data: any): table[]
---@field format fun(item: table, picker: any): table
---@field multi? boolean hand on every selected item instead of the current one
---@field on_confirm fun(choice: any, reopen: fun()) `reopen` shows the list again, as after a mutation

--- A cached resource as a source. Its `load` says itself that it is loading or has failed.
--- Bound to the repo Neovim is in when the list is opened, which a resource of no repo ignores.
---@param resource CacheResource
---@return { bind: fun(): ResourceSource }
function M.cached(resource)
  return {
    bind = function()
      local root = cache.root()

      return {
        load = function(filter, on_data, on_fail)
          resource.load(on_data, filter, on_fail, root)
        end,
        refresh = function()
          resource.drop(root)
        end,
      }
    end,
  }
end

--- A `match` for a filter field: whether `item[key]` holds the typed value, ignoring case.
function M.contains(key)
  return function(item, value)
    return (item[key] or ""):lower():find(value:lower(), 1, true) ~= nil
  end
end

--- A filter form over typed fields, its values kept for the session. A field with `match` hides
--- the items it says no to; `narrow` puts the values into what the source is asked for instead.
--- With `scope` the values are kept apart for each answer it gives, and `bind` holds on to one.
---@param fields { key: string, label: string, items?: string[]|fun(cb: fun(items: string[]?)), kind?: string, strict?: boolean, match?: fun(item: table, value: string): boolean }[]
---@param narrow? fun(filter: table, values: table<string, string>): table
---@param scope? fun(): string
---@return ResourceFilterForm
function M.field_filters(title, fields, narrow, scope)
  local stored = {} -- scope -> values

  local function over(scoped)
    local function current()
      return stored[scoped()] or {}
    end

    return {
      title = title,
      fields = function()
        return vim.tbl_map(function(field)
          return {
            key = field.key,
            label = field.label,
            items = field.items,
            kind = field.kind or "text",
            strict = field.strict,
            value = current()[field.key] or "",
            hint = "all",
          }
        end, fields)
      end,
      submit = function(data)
        local values = {}

        for _, field in ipairs(fields) do
          local value = vim.trim(data[field.key] or "")
          values[field.key] = value ~= "" and value or nil
        end

        stored[scoped()] = values

        return true
      end,
      values = function()
        local values, out = current(), {}

        for _, field in ipairs(fields) do
          if values[field.key] then
            out[#out + 1] = field.key .. ":" .. values[field.key]
          end
        end

        return out
      end,
      narrow = narrow and function(filter)
        return narrow(vim.deepcopy(filter or {}), current())
      end,
      keep = function(item)
        local values = current()

        return vim.iter(fields):all(function(field)
          local value = values[field.key]

          return not (value and field.match) or field.match(item, value)
        end)
      end,
      reset = function()
        local had = next(current()) ~= nil
        stored[scoped()] = nil

        return had
      end,
    }
  end

  local form = over(scope or function()
    return ""
  end)

  if scope then
    form.bind = function()
      local key = scope()

      return over(function()
        return key
      end)
    end
  end

  return form
end

--- `title` with each value after it.
local function with_values(title, values)
  local chunks = type(title) == "string" and { { title, "DiagnosticInfo" } } or vim.deepcopy(title)
  local last = chunks[#chunks]
  last[1] = table.concat(vim.list_extend({ last[1] }, values), " · ")

  return chunks
end

local function open_filters(spec, filters, reopen)
  require("config.utils.form").form({
    title = filters.title,
    submit_label = "apply",
    fields = filters.fields(),
    on_cancel = reopen,
    on_submit = function(data)
      local ok, err = filters.submit(data)

      if not ok then
        vim.notify(err, vim.log.levels.ERROR, spec.notify)
      end

      reopen()
    end,
  })
end

-- snacks keeps the first title it drew as a template, which has to go for a new one to show
local function retitle(picker, title)
  local win = picker.layout.root
  win.opts.title, win.meta.title_tpl = title, nil
  picker:update_titles()
end

---@param spec ResourceListSpec
---@return fun() open
function M.resource_list(spec)
  local filter_idx = 1
  local loading_id = "resource_list_" .. spec.name

  --- Show the list over `source`: filtering and reopening stay on it, so in the repo it was bound to.
  local function show(source, filter_form)
    local function again()
      show(source, filter_form)
    end

    local filter = spec.filters and spec.filters[filter_idx]

    local function title_of(data, shown)
      local title = type(spec.title) == "function" and spec.title(data, shown) or spec.title
      local values = filter_form and filter_form.values(data) or {}

      if type(spec.title) == "string" then
        values = vim.list_extend({ filter and filter.name }, values)
      elseif #values == 0 then
        return title
      end

      return with_values(title, values)
    end

    ---@param opening? boolean there is no list yet, so a failure here would leave none
    local function load(on_data, opening)
      local function answered()
        if spec.loading then
          require("snacks").notifier.hide(loading_id)
        end
      end

      if spec.loading then
        local opts = vim.tbl_extend("force", spec.notify, { id = loading_id, timeout = false })
        vim.notify(spec.loading, vim.log.levels.INFO, opts)
      end

      local form = filter_form or {}
      local asked = filter

      if form.narrow then
        asked = form.narrow(filter)
      end

      source.load(asked, function(data)
        answered()
        on_data(data)
      end, function()
        answered()

        -- or a value the source refuses would keep the list, and with it the form, from opening
        if opening and form.narrow and form.reset and form.reset() then
          vim.notify("Cleared the filters of " .. spec.name, vim.log.levels.WARN, spec.notify)
        end
      end)
    end

    local function visible(data)
      local keep = filter_form and filter_form.keep
      local items = spec.items(data)

      return keep and vim.tbl_filter(keep, items) or items
    end

    load(function(data)
      local items = visible(data)
      local actions, input_keys, list_keys = {}, {}, {}

      local own_keys = vim.list_slice(spec.keys or {})

      if filter_form then
        table.insert(own_keys, {
          "<C-f>",
          desc = "Filters",
          run = function(reopen)
            open_filters(spec, filter_form, reopen)
          end,
        })
      end

      for i, key in ipairs(own_keys) do
        local name = "key_" .. i

        input_keys[key[1]] = { name, mode = { "i", "n" }, desc = key.desc }
        list_keys[key[1]] = input_keys[key[1]]

        actions[name] = function(picker)
          picker:close()
          vim.schedule(function()
            key.run(again)
          end)
        end
      end

      if source.refresh or source.rereads then
        input_keys["<C-k>"] = { "refresh", mode = { "i", "n" }, desc = "Refresh " .. spec.name }
        actions.refresh = function(picker)
          if source.refresh then
            source.refresh()
          end

          load(function(new_data)
            if picker.closed then
              return
            end

            items = visible(new_data)
            retitle(picker, title_of(new_data, items))
            picker:refresh()
          end)
        end
      end

      if spec.filters then
        input_keys["<C-o>"] = { "cycle_filter", mode = { "i", "n" }, desc = "Cycle filter" }
        actions.cycle_filter = function(picker)
          filter_idx = filter_idx % #spec.filters + 1
          picker:close()
          vim.schedule(again)
        end
      end

      local function choose(choice)
        spec.on_confirm(choice, again)
      end

      local pick = {
        finder = function()
          return items
        end,
        format = spec.format,
        preview = spec.layout.preview and "preview" or nil,
        -- the filter and refresh keys live in the picker, so it has to stay open with nothing in it
        show_empty = true,
        layout = layout.custom_layout(vim.tbl_extend("error", { title = title_of(data, items) }, spec.layout)),
        actions = actions,
        win = { input = { keys = input_keys }, list = { keys = list_keys } },
        confirm = function(picker, item)
          close_then(picker, choose, item)
        end,
      }

      require("snacks").picker.pick(spec.multi and multi_select(pick, choose) or pick)
    end, true)
  end

  return function()
    local form = spec.filter_form

    show(spec.source.bind and spec.source.bind() or spec.source, form and form.bind and form.bind() or form)
  end
end

return M
