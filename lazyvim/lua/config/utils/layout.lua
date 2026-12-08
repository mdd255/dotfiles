local M = {}

---@class PickerSize
---@field width? number
---@field height? number

---@class SnacksLayoutOpts: PickerSize
---@field title? string
---@field preview? boolean
---@field fullscreen? boolean
---@field preview_ratio? number

---@param opts SnacksLayoutOpts
function M.custom_layout(opts)
  local preview_ratio = opts.preview_ratio or 0.75

  local size = M.flex_picker_size({
    width = opts.width,
    height = opts.height,
  })

  local layout = {
    fullscreen = opts.fullscreen or false,
    layout = {
      border = "rounded",
      width = size.width,
      height = size.height,
      title = opts.title,
      title_pos = "center",
    },
  }

  if size.is_wide_screen then
    layout.layout.box = "horizontal"

    table.insert(layout.layout, {
      box = "vertical",
      { win = "input", border = "bottom", height = 1 },
      { win = "list", border = "none" },
    })

    if opts.preview then
      table.insert(layout.layout, {
        win = "preview",
        border = "left",
        width = math.floor(layout.layout.width * preview_ratio),
      })
    end
  else
    layout.layout.box = "vertical"

    table.insert(layout.layout, {
      box = "vertical",
      { win = "input", border = "bottom", height = 1 },
      { win = "list", border = "none" },
    })

    if opts.preview then
      local adjusted_height = layout.layout.height * preview_ratio

      if opts.fullscreen then
        adjusted_height = adjusted_height * 3
      end

      table.insert(layout.layout, {
        win = "preview",
        border = "top",
        height = math.floor(adjusted_height),
      })
    end
  end

  return layout
end

---@param opts PickerSize
---@return { width: number, height: number, is_wide_screen: boolean}
function M.flex_picker_size(opts)
  local ui = vim.api.nvim_list_uis()[1]

  if not ui then
    return { width = 120, height = 40, is_wide_screen = true }
  end

  local width = opts.width or 1
  local height = opts.height or 0.4

  local max_width = math.floor(ui.width * 0.95)
  local max_height = math.floor(ui.height * 0.9)

  local is_wide_screen = vim.o.columns > vim.o.lines * 2

  if is_wide_screen then
    return {
      width = math.floor(width * max_width),
      height = math.floor(height * max_height),
      is_wide_screen = is_wide_screen,
    }
  end

  return {
    width = math.min(math.floor(max_width * width * 1.7), max_width),
    height = math.min(math.floor(max_height * height), max_height),
    is_wide_screen = is_wide_screen,
  }
end

return M
