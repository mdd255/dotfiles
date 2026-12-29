# Neovim Configuration

A powerful, well-architected Neovim setup built on LazyVim with 7,462 lines of custom Lua configuration, optimized for Colemak keyboard layout and multi-language development.

---

## Quick Start

```bash
nvim                    # Start editing
:checkhealth           # Verify setup (now fully working)
<Leader>l              # Open plugin manager
t<key>                 # LSP commands (localleader is 't')
```

---

## Documentation

### For You
- **[KEYMAPS.md](./KEYMAPS.md)** — Complete keymap reference (Colemak-optimized)
- **[CHECKHEALTH.md](./CHECKHEALTH.md)** — System health status & warnings explained
- **[SNIPPETS.md](./SNIPPETS.md)** — Custom snippet setup (JSON-based)
- **[LINTING.md](./LINTING.md)** — Linting configuration & strategy

### Directory Structure

```
~/.config/nvim/
├── init.lua                    # Entry point
├── lazy-lock.json             # Plugin lock file
├── lazyvim.json               # LazyVim config
├── .luarc.json                # lua_ls settings (vim, Snacks globals)
├── lua/
│   ├── config/                # Configuration modules
│   │   ├── options.lua        # Global options
│   │   ├── keymaps.lua        # Keymap loader
│   │   ├── keymaps/           # Modular keymaps
│   │   │   ├── core.lua       # Window nav, editing
│   │   │   ├── colemak.lua    # Colemak overrides
│   │   │   ├── lsp.lua        # LSP commands
│   │   │   ├── misc.lua       # File ops, comments
│   │   │   ├── git.lua        # Git integration
│   │   │   └── docker.lua     # Docker helpers
│   │   ├── lazy.lua           # Plugin manager setup
│   │   ├── utils/             # Shared helpers (layout, input, editor, keymap, picker, exec, form)
│   │   ├── git-functions/     # Git + GitHub CLI operations (git.lua, gh.lua, utils.lua)
│   │   ├── features/          # docker, gh-actions, lsp, package-json
│   │   ├── flash.lua          # Flash motions/text-object actions (used by plugins/flash.lua)
│   │   ├── select.lua         # Select-then-act motions and multiple cursors (see Features)
│   │   ├── multicursor-match.lua   # z/Z/S on a Visual selection
│   │   ├── multicursor-preview.lua # Typing preview at the other cursors
│   │   ├── color.lua          # Color definitions
│   │   ├── linux.lua          # Linux-specific setup
│   │   ├── macos.lua          # macOS GUI setup
│   │   ├── neovide.lua        # Neovide GUI config
│   │   ├── autocmds.lua       # Autocommands
│   │   └── ...                # Other modules
│   └── plugins/               # Plugin configurations
│       ├── lazyvim.lua        # LazyVim overrides
│       ├── lsp-config.lua     # LSP servers (biome, lua_ls, etc.)
│       ├── blink-cmp.lua      # Completion (with Supermaven AI)
│       ├── snacks.lua         # UI framework (picker, terminal, etc.)
│       ├── colorscheme.lua    # OneDarkPro + custom colors
│       ├── git.lua            # Git integration
│       ├── editing.lua        # persistence, ts-comments, recorder
│       ├── flash.lua          # Flash spec, keys off (actions in config/flash.lua)
│       ├── disable.lua        # LazyVim defaults turned off
│       ├── which-key.lua      # Keymap hints
│       └── ...                # 19+ plugin configs
├── snippets/                  # Custom JSON snippets
│   ├── global.json
│   ├── javascript.json
│   ├── typescript.json
│   ├── lua.json
│   ├── python.json
│   ├── go.json
│   ├── sql.json
│   └── http.json
└── README.md                  # This file
```

---

## Architecture Notes

- **Namespaced modules**: a folder with `init.lua` re-exports its parts, so callers keep a single
  `require` (`config.utils`, `config.git-functions`). Name collisions assert at load.
- **Specs stay declarative**: plugin files hold opts and keys; logic lives in `config/` (e.g. `config/flash.lua`).
- **Helpers to reuse** (`config.utils`):
  - `utils.map` / `utils.unmap` for keymaps (defaults: modes `n`+`x`, silent, noremap).
  - `utils.run(cmd, opts, cb)` for `vim.system` with a scheduled callback.
  - `utils.exec_async`, `utils.system_async` for notifying commands.
  - `utils.notifier(title)` for per-feature notify opts.
  - `utils.menu_picker`, `utils.action_menu(actions, ctx, handler, opts)` for pickers.
  - `utils.form` for multi-field forms.
  - `utils.feed`, `utils.typed_count` for handing keys on.
  - `utils.line_at`, `utils.matches`, `utils.before`, `utils.read_char` for buffer positions and typed characters.
- **Lazy loading**: `config/features/package-json` loads on the first JS/TS/JSON buffer (see `autocmds.lua`).

---

## Features

### HackerRank

`:HackerRank <login|list|run|submit|language|account>`. A problem opens in TypeScript, or MySQL for SQL; switch to
any language it offers.

| Key | Action |
|-----|--------|
| `<leader>Hi` | Log in |
| `<leader>Hl` | Problem list, easiest first, unsolved by default. In the picker: `<C-f>` status, difficulty and subdomain form, `<C-t>` track, `<C-l>` skill |
| `<leader>Hr` | Run the sample tests |
| `<leader>Hs` | Submit |
| `<leader>HL` | Pick another language |
| `<leader>Ha` | Account summary |

To log in, copy the `_hrank_session` cookie value from your browser's DevTools
(Application or Storage, then Cookies) and paste it at the prompt. It gives full
access to the account and is kept in `~/.local/share/nvim/hackerrank/session`.

Solutions are saved as `~/hackerrank/<track>/<problem>/solution-<language>.<ext>` and are
never overwritten. Change the directory or the default language with
`require("config.features.hackerrank").setup({ root = "~/code/hr", lang = "go" })`.
The whole file is sent, without the `hr:begin` and `hr:end`
marker lines; keep both.

### Language Support
- **JavaScript/TypeScript**: Biome (formatter + linter), Supermaven AI completion
- **Lua**: lua_ls, Stylua formatter
- **Python**: pyright, python-lsp
- **Rust**: rust-analyzer, Rustfmt
- **SQL**: database autocompletion (dbab)
- **HTTP**: Kulala (REST client)
- **C/C++**: clangd
- **Go**: gopls

### IDE Features
- **Code completion**: Blink.cmp with Supermaven AI
- **Snippets**: Custom JSON snippets (global + per-language)
- **Git integration**: 1,800 lines of sophisticated git functions
- **Formatting**: Biome (JS/TS), Stylua (Lua), Rustfmt (Rust)
- **Diagnostics**: LSP-powered diagnostics with Snacks picker
- **File explorer**: Snacks explorer with git awareness
- **Terminal**: Integrated terminal mode
- **Markdown preview**: nvim-md-preview with pandoc export
- **REST client**: Kulala for HTTP requests

### Navigation
- **Colemak-optimized**: All navigation uses Colemak home row (n/e/i/h → down/up/right/left)
- **Fuzzy finder**: Snacks picker for files, grep, symbols, diagnostics
- **Jump history**: H/I keys for jump list navigation
- **Window management**: Smart resize, split navigation

### Select Then Act (`config/select.lua`)

Helix-style: a motion highlights text, the next key acts on it. Neovim stays in Normal mode,
and any other command drops the highlight and runs as usual.

| Key | Action |
|---|---|
| `W` / `B` | Flash jump to a word start / end |
| `w` / `b` | Select next / previous word. A count selects that many words |
| `l` / `L` + char | Like Vim `t` / `T`: select forward / back up to the char, across lines |
| `.` / `,` | After `l`/`L`: extend to the next match / shrink back |
| `c` `y` `d` `p` | Change, yank, delete, replace the selection |
| `k` / `a` | Insert before / after it |
| `S` + bracket or quote | Wrap it |
| `Tab` | Grow the selection to the surrounding syntax node |
| `z` / `Z` | Add a cursor at the next match / all matches |
| `;` `si` `fw` | Comment, substitute form, grep |
| `Esc` | Drop the selection and extra cursors |

With several cursors, `w`/`b`/`l`/`L` select in Visual mode at each of them. A macro cannot add
cursors: `z` stops the macro with a warning.

With several cursors, `k`/`a` insert before/after every selection, so `a(`-style text objects are
unavailable in Visual mode until `Esc`.

With several cursors, typing is previewed at each of them and applied on `Esc`
(`config/multicursor-preview.lua`; `o`/`O` are not previewed).

`z`, `Z` and `S` also work on a Visual selection (e.g. after `Tab`); on a linewise or multiline
selection `z` keeps its Vim meaning (`zf`, `zz`). While text is selected,
`dd`/`dw`-style commands need `Esc` first. Test: `nvim --headless -u NONE -l tests/select_spec.lua`.

### UI/UX
- **OneDarkPro colorscheme** with custom color overrides
- **Rounded borders** on windows/floats
- **Custom forms** for substitute/rename operations
- **Live highlighting** in search/replace
- **Notifications** via Snacks

---

## Configuration

### Edit Keymaps

```bash
# Colemak navigation remaps
nvim ~/.config/nvim/lua/config/keymaps/colemak.lua

# Core editing & window nav
nvim ~/.config/nvim/lua/config/keymaps/core.lua

# LSP commands
nvim ~/.config/nvim/lua/config/keymaps/lsp.lua

# File operations, comments, misc
nvim ~/.config/nvim/lua/config/keymaps/misc.lua
```

### Edit Snippets

```bash
# Edit JavaScript snippets
nvim ~/.config/nvim/snippets/javascript.json

# Edit global snippets (all languages)
nvim ~/.config/nvim/snippets/global.json
```

Snippets reload automatically on save (hot reload enabled).

### Add LSP Server

1. Edit `~/.config/nvim/lua/plugins/lsp-config.lua`
2. Add server config to `servers` table
3. Add to `ensure_installed` in Mason config
4. Restart Neovim

Example:
```lua
rust_analyzer = {
  cmd = { "rust-analyzer" },
  filetypes = { "rust" },
  root_markers = { "Cargo.toml" },
},
```

### Customize Colors

Edit `~/.config/nvim/lua/plugins/colorscheme.lua`:

```lua
local color = require("config.color")
color.black = "#000000"  -- Override default
```

---

## Verification

### System Health

```bash
nvim -c "checkhealth" -c "qa"
```

**Current status**: ✅ All LSPs ready, minor optional warnings (see CHECKHEALTH.md)

### LSP Status

```bash
nvim -c "LspInfo" -c "qa"
```

Shows all configured and running LSP clients.

---

## Recent Fixes

### Bug Fix: Snacks Headless Mode (Fixed)

**Issue**: vim.api.nvim_list_uis() returned nil in headless mode, crashing Snacks
**Fix**: Added nil check with fallback dimensions in utils.lua:365
**Status**: PASS - Tested and working

---

## Performance

- **Lazy loading**: Only 11 plugins load on startup
- **No unnecessary features**: matchit, matchparen, netrwPlugin disabled
- **Fast startup**: Less than 100ms on modern hardware
- **Large file handling**: Snacks.bigfile handles multi-MB files gracefully

---

## Recommended Workflow

1. **Navigate**: Use Colemak keys (n/e for down/up, i for right, h for left)
2. **Jump definitions**: Press `tt` to open definition picker
3. **Rename**: Press `tr` to rename symbol
4. **Code action**: Press `t<Return>` for fixes/actions
5. **Search**: Press `/` to search, `<C-n>/<C-e>` to navigate matches
6. **Comment**: Press `;` to toggle comment
7. **Find/Replace**: Press `si` for advanced replace form
8. **Terminal**: Use embedded `:terminal` or `<C-t>` to toggle

---

## Plugin Management

### Update Plugins

```bash
nvim -c "Lazy sync" -c "quit"
```

### View Plugin Status

```bash
nvim -c "Lazy" -c "quit"
```

Or press `<Leader>l` inside Neovim.

### Installed Plugins (~50)

**Core**:
- LazyVim, lazy.nvim

**Completion**:
- Blink.cmp, Supermaven, dbab (database)

**LSP**:
- nvim-lspconfig, mason, conform, nvim-lint

**UI**:
- Snacks (picker, terminal, explorer, indent, scroll)
- Lualine (statusline)
- OneDarkPro (colorscheme)

**Git**:
- Diffview, Lazygit integration, custom git functions

**Editing**:
- Select-then-act + multicursor.nvim, grug-far (find/replace), mini.pairs
- nvim-ts-autotag, nvim-treesitter

**Other**:
- Noice (command line UI), which-key (keymap hints)
- Persistence (session saving), markdown preview

---

## Keyboard Layout

**Colemak**: DHVAK layout
- **Home row** (instead of jkl;): 
  - `n` = down (DVO)
  - `e` = up (DVO)
  - `i` = right (DVO)
  - `h` = left (same as QWERTY)

All navigation keymaps are Colemak-optimized across:
- Neovim
- Hyprland (window manager)
- System commands

---

## Related

- **Hyprland config**: `~/.config/hypr/`
- **Omarchy system**: `omarchy --help`
- **Kitty terminal**: `~/.config/kitty/kitty.conf`

---

## Tips

1. **Discover keymaps**: Press `?` after any `<Leader>` key (via which-key)
2. **Find issues**: Run `:checkhealth` to verify LSPs/dependencies
3. **View LSP state**: Run `:LspInfo` or `:Mason`
4. **Reload config**: Changes hot-reload automatically (most files)
5. **Clear highlights**: Press `<Esc>` to clear search highlighting
6. **Rename tab**: Press `T` to rename current tab
7. **Quick save**: Press `ss` to save without format
8. **Reload file**: Press `R` to reload from disk

---

## Contributing to Your Config

To extend/modify:

1. **Keymaps**: Edit `keymaps/*.lua` files (reload auto on save)
2. **Options**: Edit `config/options.lua` for global vim options
3. **Plugins**: Add plugin files to `plugins/` or modify existing ones
4. **Colors**: Edit `config/color.lua` and `plugins/colorscheme.lua`
5. **LSPs**: Edit `plugins/lsp-config.lua` for server setup

---

## Troubleshooting

**LSP not working**:
```bash
nvim -c "LspInfo"              # Check if server is running
nvim -c "checkhealth nvim.lsp" # Verify setup
mason-lspconfig-wrapper info   # Verify dependencies
```

**Completion not showing**:
- Press `<Ctrl+D>` to trigger completion manually
- Check `:LspInfo` to see active servers
- Verify Supermaven API key (if using AI completion)

**Performance issues**:
- Run `:Lazy profile start` / `:Lazy profile end` to profile startup
- Check for large files (Snacks handles them, but can be slow)

**Snippets not working**:
- Verify JSON syntax in `snippets/*.json`
- Use `<Tab>` to trigger completion (snippet source is first)
- Check `:Inspect` to see which completions are available

---

## License & Notes

**Custom config**: Built on LazyVim starter template
**Version**: Neovim 0.12.6+ (some features require 0.11.2+)
**Dependencies**: git, ripgrep, fd, fzf, curl (for LazyVim)
**Optional**: LSP servers installed via Mason, various formatters

---

**Status**: PASS - Production-ready

See individual docs for detailed info:
- KEYMAPS.md - Full keymap reference
- CHECKHEALTH.md - System health and dependencies
- SNIPPETS.md - Snippet usage and customization
- LINTING.md - Linting setup and options
