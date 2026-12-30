---@diagnostic disable: undefined-global
-- Diffview options, keymaps and hooks (progress counter in the tabline, gitsigns blame off).
local chrome = require("config.utils.chrome")
local git = require("config.features.git")
local progress = require("config.features.git.diff_progress")

local M = {}

function M.setup()
  local actions = require("diffview.actions")

  local function stage_all()
    actions.stage_all()
    vim.notify("Git: staged all files")
  end

  local function update_diffview_progress()
    progress.update(require("diffview.lib").get_current_view())
  end

  local blame_was_on = false

  local opts = {
    enhanced_diff_hl = true,
    hooks = {
      view_opened = function()
        progress.opened()

        local tab = vim.api.nvim_get_current_tabpage()
        chrome.bare_tab(tab)

        vim.defer_fn(function()
          update_diffview_progress()

          local gs_ok, gs = pcall(require, "gitsigns")
          if gs_ok then
            local cfg_ok, cfg = pcall(require, "gitsigns.config")
            if cfg_ok then
              -- only ever set: a second view finds blame already off
              if cfg.config.current_line_blame then
                blame_was_on = true
                gs.toggle_current_line_blame()
              end
            end
          end

          -- again: diffview sets its windows up after the view has opened
          if vim.api.nvim_tabpage_is_valid(tab) then
            chrome.bare_tab(tab)
          end
        end, 200)
      end,

      view_post_layout = function()
        progress.laid_out()
        vim.schedule(update_diffview_progress)
      end,

      diff_buf_win_enter = function()
        vim.schedule(update_diffview_progress)
      end,

      view_closed = function()
        progress.closed()

        if blame_was_on then
          local gs_ok, gs = pcall(require, "gitsigns")
          if gs_ok then
            gs.toggle_current_line_blame()
          end
          blame_was_on = false
        end
      end,
    },
    view = {
      default = {
        layout = "diff2_horizontal",
      },
    },
    file_panel = {
      listing_style = "list",
      win_config = {
        position = "bottom",
        height = 10,
      },
    },
    keymaps = {
      view = {
        { "n", "<Leader>q", "<Cmd>DiffviewClose<CR>", { desc = "DiffviewClose" } },
        { "n", "-", actions.toggle_files, { desc = "Toggle file explorer" } },
        { "n", "S", stage_all, { desc = "Stage all" } },
        {
          "n",
          "<Tab>",
          function()
            actions.select_next_entry()
            vim.schedule(update_diffview_progress)
          end,
          { desc = "Next file" },
        },
        {
          "n",
          "<S-Tab>",
          function()
            actions.select_prev_entry()
            vim.schedule(update_diffview_progress)
          end,
          { desc = "Prev file" },
        },
        { "n", "gcn", actions.next_conflict, { desc = "Goto next conflict" } },
        { "n", "gce", actions.prev_conflict, { desc = "Goto prev conflict" } },
        { "n", "gco", actions.conflict_choose_all("ours"), { desc = "Git conflict choose ours" } },
        { "n", "gct", actions.conflict_choose_all("theirs"), { desc = "Git conflict choose theirs" } },
        { "n", "gca", actions.conflict_choose_all("all"), { desc = "Git conflict choose all" } },
        { "n", "gcN", actions.conflict_choose_all("none"), { desc = "Git conflict choose none" } },
        { "n", "gcb", actions.conflict_choose_all("base"), { desc = "Git conflict choose base" } },
      },
      file_panel = {
        { "n", "-", actions.toggle_files, { desc = "Toggle file explorer" } },
        { "n", "<Leader>q", "<Cmd>DiffviewClose<CR>", { desc = "DiffviewClose" } },
        { "n", "<Esc>", actions.toggle_files, { desc = "Toggle file explorer" } },
        { "n", "S", stage_all, { desc = "Stage all" } },
        { "n", "s<Cr>", git.git_commit, { desc = "Git commit" } },
        { "n", "sA", git.git_commit_amend, { desc = "Git commit amend" } },
      },
      file_history_panel = {
        { "n", "<Leader>q", "<Cmd>DiffviewClose<CR>", { desc = "DiffviewClose" } },
        { "n", "-", actions.toggle_files, { desc = "Toggle file explorer" } },
        { "n", "<Esc>", actions.toggle_files, { desc = "Toggle file explorer" } },
      },
    },
  }

  require("diffview").setup(opts)
end

return M
