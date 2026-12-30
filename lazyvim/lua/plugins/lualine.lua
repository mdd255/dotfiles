local color = require("config.color")

local theme = {
  normal = {
    a = { bg = color.black, fg = color.blue },
    b = { bg = color.black, fg = color.blue },
    c = { bg = color.black, fg = color.blue },
  },
}

local trim_ft = function(full_filename)
  local filename = full_filename:match("^(.*)%.")

  if not filename then
    return full_filename
  end

  return filename
end

local shorten_filename = function(full_filename, context)
  if full_filename:sub(1, 1) == "." then
    return full_filename
  end

  local filename = trim_ft(full_filename)

  local progress = context and require("config.features.git.diff_progress").text(context.tabnr)

  if progress then
    return filename .. " " .. progress
  end

  return filename
end

local file_path = {
  "filename",
  file_status = true,
  path = 1,
  shorting_target = 50,
  cond = function()
    return not vim.bo.filetype:match("claudecode")
  end,
}

local tabs = {
  "tabs",
  mode = 1,
  fmt = shorten_filename,
  tabs_color = {
    active = { bg = color.black, fg = color.blue },
    inactive = { bg = color.black, fg = color.gray },
  },
  max_length = function()
    return vim.o.columns * 0.65
  end,
}

local mode = {
  "mode",
  icons_enabled = true,
  icon = "󱀤",
}

local diff = {
  "diff",
  colored = false,
  symbols = { added = " ", modified = " ", removed = " " },
}

local branch = {
  "branch",
  icon = "",
  fmt = function(str)
    return require("config.utils.text").head(str, 80)
  end,
}

local diagnostics = {
  "diagnostics",
  colored = false,
}

local lsp_status = {
  "lsp_status",
  icon = "󰙴 ",
}

local project_name = function()
  local cwd = (vim.uv or vim.loop).cwd()
  return " " .. string.gsub(cwd, "^.*/", "")
end

return {
  "nvim-lualine/lualine.nvim",
  config = function()
    local recorder = require("recorder")

    require("lualine").setup({
      sections = {
        lualine_a = {},
        lualine_b = { mode },
        lualine_c = { branch, diff, lsp_status },
        lualine_x = { "searchcount", recorder.recordingStatus, recorder.displaySlots },
        lualine_y = { diagnostics, file_path, "location", "progress" },
        lualine_z = {},
      },
      tabline = {
        lualine_a = {},
        lualine_b = { project_name },
        lualine_c = {},
        lualine_x = {},
        lualine_y = { tabs },
        lualine_z = {},
      },
      winbar = {},
      extensions = {},
      options = {
        icons_enabled = true,
        theme = theme,
        component_separators = { left = "", right = "" },
        section_separators = { left = "", right = "" },
        always_divide_middle = true,
        disabled_filetypes = {
          "",
          "snacks_terminal",
          "snacks_dashboard",
          "claudecode",
        },
      },
    })
  end,
}
