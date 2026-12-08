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

function M.menu_picker(items, on_confirm, opts)
  opts = opts or {}

  local confirm = opts.confirm
    or function(picker, item)
      picker:close()

      if item then
        vim.schedule(function()
          on_confirm(item)
        end)
      end
    end

  require("snacks").picker.pick({
    finder = opts.finder or function()
      return items
    end,

    format = opts.format or menu_default_format,

    preview = opts.preview,
    multi = opts.multi,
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
  })
end

--- Menu of actions (items with `key`) that dispatches the chosen key.
--- `handler` is either fun(key, ctx) or a table { [key] = fun(ctx) }.
---@param actions table[]
---@param ctx any
---@param handler fun(key: string, ctx: any)|table<string, fun(ctx: any)>
---@param opts? table  menu_picker opts
function M.action_menu(actions, ctx, handler, opts)
  M.menu_picker(actions, function(item)
    if type(handler) == "function" then
      handler(item.key, ctx)
    elseif handler[item.key] then
      handler[item.key](ctx)
    end
  end, opts)
end

function M.make_refresh_action(invalidate_fn, fetch_fn, populate_fn)
  return function(picker)
    invalidate_fn()

    fetch_fn(function(new_data)
      if not new_data then
        return
      end

      populate_fn(new_data)
      picker:refresh()
    end)
  end
end

return M
