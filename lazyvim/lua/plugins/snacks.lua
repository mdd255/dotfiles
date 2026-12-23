local logo = require("config.logo")
local utils = require("config.utils")

-- resolved on every picker open, so sizes follow the current UI dimensions
local function custom_layout(opts)
  return function()
    return utils.custom_layout(opts)
  end
end

return {
  "folke/snacks.nvim",
  lazy = false,
  keys = {
    { "<Leader>ff", false },
    { "<Leader>fb", false },
    { "<Leader>fB", false },
    { "<Leader>fc", false },
    { "<Leader>fe", false },
    { "<Leader>fE", false },
    { "<Leader>fF", false },
    { "<Leader>fg", false },
    { "<Leader>fp", false },
    { "<Leader>fr", false },
    { "<Leader>fR", false },
    { "<Leader>un", false },
    { "<Leader>uC", false },
    { "<Leader>/", false },
    { "<Leader>.", false },
    { "<Leader>,", false },
    { "<Leader>S", false },
    { "<Leader>Q", false },
    { "<Leader>:", false },
    { "<Leader>E", false },
    { "<Leader>gd", false },
    { "<Leader>gD", false },
    { "<Leader>gi", false },
    { "<Leader>gI", false },
    { "<Leader>gp", false },
    { "<Leader>gP", false },
    { "<Leader>gs", false },
    { "<Leader>gS", false },
    { "<Leader>dps", false },
  },
  opts = {
    toggle = { enabled = false },
    scope = { enabled = false },
    image = { enabled = false },
    zen = { enabled = false },
    win = { enabled = false },
    scratch = { enabled = true },
    words = { enabled = false },
    animate = { enabled = true },
    input = { enabled = true },
    notifier = { enabled = true },
    scroll = { enabled = true },
    statuscolumn = { enabled = false },
    terminal = {
      enabled = true,
      start_insert = true,
      auto_insert = false,
      auto_close = true,
    },
    explorer = { enabled = true },
    indent = { enabled = true, char = "▏" },
    styles = { notification = { wo = { wrap = true } } },
    picker = {
      prompt = " ",
      actions = {
        load_session_no_terminals = function(picker, item)
          for _, buf in ipairs(vim.api.nvim_list_bufs()) do
            if vim.bo[buf].buftype == "terminal" then
              vim.api.nvim_buf_delete(buf, { force = true })
            end
          end
          Snacks.picker.actions.load_session(picker, item)
        end,
        select_and_clear = function(picker)
          picker.list:select()
          vim.api.nvim_buf_set_lines(picker.input.win.buf, 0, -1, false, { "" })
        end,
        clear_input = function(p)
          p.input:set("")
        end,
        clear_and_focus_list = function(p)
          p.input:set("")
          p:focus("list")
        end,
        select_all = function(picker)
          local items = picker.list.items
          local all_selected = #picker.list.selected == #items
          picker.list:set_selected(all_selected and {} or items)
        end,
        cmd_execute = function(picker, item)
          picker:close()

          if item and item.cmd then
            vim.schedule(function()
              vim.cmd(item.cmd)
            end)
          end
        end,
        history_delete = function(picker)
          local item = picker:current()

          if not item or not item.cmd then
            return
          end

          vim.fn.histdel("cmd", "\\V\\^" .. vim.fn.escape(item.cmd, "\\") .. "\\$")
          picker:refresh()
        end,
      },
      formatters = {
        file = {
          show_idx = false,
        },
      },
      matcher = {
        cwd_bonus = true,
        frecency = true,
      },
      win = {
        list = {
          minimal = true,
        },
        preview = {
          minimal = true,
          wo = {
            wrap = true,
          },
        },
        input = {
          minimal = true,
          keys = {
            ["<C-i>"] = { "preview_scroll_up", mode = { "n", "i" } },
            ["<Esc>"] = { "close", mode = { "n", "i" } },
            ["<C-n>"] = { "list_down", mode = { "n", "i" } },
            ["<C-e>"] = { "list_up", mode = { "n", "i" } },
            ["<C-h>"] = { "preview_scroll_down", mode = { "n", "i" } },
            ["<C-l>"] = { "clear_input", mode = { "i" } },
            ["<C-a>"] = { "select_all", mode = { "i" } },
          },
        },
      },
      sources = {
        lsp_references = {
          include_declaration = false,
        },
        icons = {
          layout = custom_layout({
            title = " Icons",
            width = 0.5,
          }),
        },
        projects = {
          format = "project_name",
          recent = true,
          confirm = "load_session_no_terminals",
          max_depth = 3,
          patterns = {
            ".git",
            "package.json",
          },
          dev = {
            "~/.config/dotfiles/",
            "~/Projects/priv/",
            "~/Projects/ABD/",
          },
          projects = vim
            .iter({ "*/.git", "*/package.json", "*/*/.git", "*/*/package.json" })
            :map(function(pattern)
              return vim.fn.glob("~/Projects/ABD/" .. pattern, true, true)
            end)
            :flatten()
            :map(vim.fs.dirname)
            :totable(),
          layout = custom_layout({
            title = " Projects",
            width = 0.3,
          }),
        },
        command_history = {
          confirm = "cmd_execute",
          win = {
            list = { keys = { ["<C-k>"] = { "history_delete", mode = { "n" } } } },
            input = { keys = { ["<C-k>"] = { "history_delete", mode = { "i" } } } },
          },
          transform = function(item)
            local text = item.cmd or item.text or ""

            if #text <= 3 or text:match("^%d+$") then
              return false
            end
          end,
          layout = custom_layout({
            title = " Cmd history",
            width = 0.55,
          }),
        },
        files = {
          layout = custom_layout({
            title = " Files",
            width = 0.55,
          }),
          hidden = true,
          ignored = true,
          exclude = {
            "node_modules",
            ".git",
            ".turbo",
            "package-lock.json",
            "yarn.lock",
            "dist",
            "build",
          },
        },
        recent = {
          format = "recent_file",
          layout = custom_layout({
            title = " Recent",
            preview = true,
            preview_ratio = 0.7,
            fullscreen = true,
          }),
        },
        buffers = {
          layout = custom_layout({
            title = " Buffers",
            width = 0.55,
          }),
        },
        highlights = {
          layout = custom_layout({
            title = " Highlights",
            width = 0.8,
            preview = true,
          }),
        },
        grep = {
          hidden = true,
          ignored = true,
          exclude = {
            "node_modules",
            ".git",
            "package-lock.json",
            "yarn.lock",
            "dist",
            "build",
          },
          layout = custom_layout({
            title = " Search",
            preview = true,
            preview_ratio = 0.75,
            fullscreen = true,
          }),
        },
        git_status = {
          layout = custom_layout({
            title = " Git status",
            preview = true,
            fullscreen = true,
          }),
        },
        notifications = {
          layout = custom_layout({
            title = " Notifications",
            preview = true,
            fullscreen = true,
          }),
        },
        undo = {
          layout = custom_layout({
            title = " Undo",
            preview = true,
            fullscreen = true,
          }),
        },
        grep_word = {
          layout = custom_layout({
            title = " Search",
            preview = true,
            fullscreen = true,
          }),
        },
        keymaps = {
          layout = custom_layout({
            title = " Keymaps",
            preview = true,
            fullscreen = true,
          }),
        },
        explorer = {
          hidden = true,
          ignored = false,
          diagnostics = false,
          replace_netrw = true,
          jump = { close = true },
          layout = {
            fullscreen = false,
            layout = {
              width = 45,
              position = "right",
              box = "vertical",
            },
          },
          win = {
            list = {
              keys = {
                ["<C-f>"] = { "focus_input", mode = { "n" } },
                ["m"] = { "list_scroll_down", mode = { "n" } },
                ["M"] = { "list_scroll_up", mode = { "n" } },
                ["u"] = { "explorer_move", mode = { "n" } },
              },
            },
            input = {
              layout = { border = "rounded" },
              keys = {
                ["<Esc>"] = { "clear_and_focus_list", mode = { "i" } },
              },
            },
          },
        },
      },
    },
    dashboard = {
      -- letters instead of digits, colemak home-row first; snacks drops hjklq itself
      autokeys = "arstdhiowfpgjluy;",
      preset = {
        -- uppercase keys so they never take a letter from the project autokeys
        keys = {
          { icon = "󰚰", key = "<Tab>", desc = "Restore Session", section = "session" },
          {
            icon = "󰁡",
            key = "<Space>",
            desc = "Update (plugins + mason)",
            action = function()
              require("config.updater").update_all()
            end,
          },
          { icon = "", key = "q", desc = "Quit", action = ":qa" },
        },
        header = logo,
      },
      formats = {
        desc = function(item, ctx)
          local text = item.desc
          local width = ctx.width or 0
          local fill = math.max(width - vim.api.nvim_strwidth(text) - 1, 1)
          return { { text, hl = "desc" }, { " " .. ("_"):rep(fill), hl = "NonText" } }
        end,
        file = function(item, ctx)
          local name = vim.fn.fnamemodify(item.file, ":t")

          if item.icon == "directory" then
            -- "<name>____<key>": fill the gap up to the right-aligned key
            local width = ctx.width or 0

            if width > 2 and vim.api.nvim_strwidth(name) > width - 2 then
              name = "…" .. name:sub(-(width - 3))
            end

            local fill = math.max(width - vim.api.nvim_strwidth(name) - 1, 1)
            return { { name, hl = "file" }, { " " .. ("_"):rep(fill), hl = "NonText" } }
          end

          local root = Snacks.git.get_root(item.file)
          local project = root and vim.fn.fnamemodify(root, ":t") or nil

          if ctx.width and project and #project + 1 + #name > ctx.width then
            local avail = ctx.width - #project - 2
            name = avail > 1 and "…" .. name:sub(-(avail - 1)) or name
          elseif ctx.width and #name > ctx.width then
            name = "…" .. name:sub(-(ctx.width - 1))
          end

          return project and { { project .. "/", hl = "dir" }, { name, hl = "file" } } or { { name, hl = "file" } }
        end,
      },
      sections = {
        { section = "header" },
        { icon = "", title = "Recent Projects", section = "projects", limit = 15, indent = 5, padding = 1 },
        { section = "keys", padding = 2 },
        { section = "startup" },
      },
    },
  },
  config = function(_, opts)
    require("snacks").setup(opts)

    Snacks.picker.format.project_name = function(item, _opts)
      local path = item.file or item.cwd or ""
      local name = vim.fn.fnamemodify(path, ":t")
      return { { name, "SnacksPickerFile" } }
    end

    Snacks.picker.format.recent_file = function(item, picker)
      local ret = {}
      local name = vim.fn.fnamemodify(item.file, ":t")
      local root = Snacks.git.get_root(item.file)
      local project = root and vim.fn.fnamemodify(root, ":t")

      if picker.opts.icons.files.enabled ~= false then
        local icon, hl = Snacks.util.icon(name, "file", { fallback = picker.opts.icons.files })
        icon = Snacks.picker.util.align(icon, picker.opts.formatters.file.icon_width or 2)
        ret[#ret + 1] = { icon, hl, virtual = true }
      end

      if project then
        ret[#ret + 1] = { project .. "/", "SnacksPickerDirectory" }
      end

      ret[#ret + 1] = { name, "SnacksPickerFile" }

      return ret
    end

    Snacks.picker.format.ui_select = function(_opts)
      _opts = _opts or {}
      local format_item = _opts.format_item or tostring

      return function(item)
        return { { format_item(item.item) } }
      end
    end

    vim.ui.select = Snacks.picker.select

    local findConfigFileCmd = "<cmd>lua Snacks.picker.files({ cwd = vim.fn.stdpath('config') })<Cr>"

    -- finder keys
    utils.map({
      { "ff", "<cmd>lua Snacks.picker.files()<Cr>", { desc = "Find files" } },
      { "fi", "<cmd>lua Snacks.picker.icons()<Cr>", { desc = "Find icons" } },
      { "fb", "<cmd>lua Snacks.picker.buffers()<Cr>", { desc = "Find buffers" } },
      { "fc", findConfigFileCmd, { desc = "Find config files" } },
      { "fr", "<cmd>lua Snacks.picker.recent()<Cr>", { desc = "Find recents" } },
      { "fp", "<cmd>lua Snacks.picker.projects()<Cr>", { desc = "Find projects" } },
      { "fk", "<cmd>lua Snacks.picker.keymaps()<Cr>", { desc = "Find keymaps" } },
      { "fh", "<cmd>lua Snacks.picker.highlights()<Cr>", { desc = "Find highlights" } },
      { "fw", "<cmd>lua Snacks.picker.grep_word()<Cr>", { desc = "Grep word/selection", modes = { "n", "x" } } },
      { "fo", "<cmd>lua Snacks.picker.command_history()<Cr>", { desc = "Find command history" } },
      { "fu", "<cmd>lua Snacks.picker.undo()<Cr>", { desc = "Find undo history" } },
      { "fn", "<cmd>lua Snacks.picker.notifications()<Cr>", { desc = "Find notifications" } },
    }, { modes = "n" })

    local snacks_augroup = vim.api.nvim_create_augroup("SnacksConfig", { clear = true })

    vim.api.nvim_create_autocmd("WinEnter", {
      group = snacks_augroup,
      callback = function()
        if vim.bo.filetype == "snacks_picker_input" and vim.fn.mode():sub(1, 1) ~= "i" then
          vim.schedule(function()
            if vim.bo.filetype == "snacks_picker_input" then
              vim.cmd("startinsert!")
            end
          end)
        end
      end,
    })

    -- covers every session load path (project picker, dashboard, :lua require("persistence").load())
    vim.api.nvim_create_autocmd("User", {
      group = snacks_augroup,
      pattern = "PersistenceLoadPost",
      callback = function()
        local cache = require("config.cache")
        cache.invalidate_pattern("gh.prs")
        cache.invalidate_pattern("gh.runs")
        cache.invalidate_pattern("gh.collaborators")
      end,
    })

    vim.api.nvim_create_autocmd("FileType", {
      group = snacks_augroup,
      pattern = "claudecode",
      callback = function(ev)
        utils.map("<C-Cr>", function()
          Snacks.scratch()

          vim.schedule(function()
            vim.opt_local.ft = "text"
            vim.opt_local.number = false
            vim.opt_local.statuscolumn = ""

            local buf = vim.api.nvim_get_current_buf()
            vim.b[buf].completion = false -- no blink completion in the scratchpad

            local function accept_scratch()
              vim.cmd("%y+")
              vim.cmd("close")

              vim.schedule(function()
                vim.api.nvim_paste(vim.fn.getreg("+"), true, -1)
              end)
            end

            local map_opts = { buffer = buf, nowait = true }
            utils.map("<C-Cr>", accept_scratch, vim.tbl_extend("force", map_opts, { modes = { "i", "n" } }))

            utils.map("<Leader>q", function()
              vim.cmd("close")
            end, vim.tbl_extend("force", map_opts, { modes = "n" }))
          end)
        end, { modes = "t", buffer = ev.buf, desc = "Open scratch float from terminal" })
      end,
    })

    -- misc keymaps
    utils.map({
      { "<C-Cr>", "<cmd>lua Snacks.terminal()<Cr>", { desc = "Toggle terminal", modes = { "n", "i", "t" } } },
      { "-", "<cmd>lua Snacks.picker.explorer()<Cr>", { desc = "Toggle explorer" } },
      { "/", "<cmd>lua Snacks.picker.lines()<Cr>", { desc = "Grep current buffer" } },
      { "<kDivide>", "<cmd>lua Snacks.picker.lines()<Cr>", { desc = "Grep current buffer (keypad /)" } },
      { "<Leader><Space>", "<cmd>lua Snacks.picker.resume()<Cr>", { desc = "Resume last picker" } },
      { "sr", "<cmd>lua Snacks.rename.rename_file()<Cr>", { desc = "Rename file (LSP-aware)" } },
    }, { modes = "n" })
  end,
}
