-- Run from lazyvim/: nvim --headless -u NONE -l tests/select_spec.lua
-- Drives a child Neovim over RPC so typed keys and autocmds behave as in a real session.
local root = vim.fn.getcwd()
local plugin = vim.fn.stdpath("data") .. "/lazy/multicursor.nvim"
assert(vim.uv.fs_stat(plugin), "multicursor.nvim is not installed")

local nvim = vim.fn.jobstart({ vim.v.progpath, "--embed", "--headless", "-u", "NONE", "-i", "NONE", "-n" }, { rpc = true })
local function lua(code, ...)
  return vim.rpcrequest(nvim, "nvim_exec_lua", code, { ... })
end

lua(
  [[
  local root, plugin = ...
  package.path = root .. "/lua/?.lua;" .. package.path
  vim.opt.rtp:prepend(plugin)
  vim.opt.rtp:prepend(root) -- test this checkout, not whatever ~/.config/nvim points at
  vim.g.mapleader = " "
  require("multicursor-nvim").setup()
  require("config.features.preselect").setup()
  require("config.features.preselect.match").setup()
  require("config.features.preselect.preview").setup()
]],
  root,
  plugin
)

local function type_keys(keys)
  for _, key in ipairs(vim.fn.split(keys, [[\(<[^<>]\+>\|.\)\zs]])) do
    vim.rpcrequest(nvim, "nvim_input", key)
    vim.wait(5)
  end
  vim.wait(30)
end

local function setup(lines, row, col)
  type_keys("<Esc><Esc>")
  lua(
    [[
    local lines, row, col = ...
    require("multicursor-nvim").clearCursors()
    require("config.features.preselect").clear()
    vim.cmd("enew!")
    vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
    vim.api.nvim_win_set_cursor(0, { row or 1, col or 0 })
    vim.fn.setreg('"', "REG")
  ]],
    lines,
    row or 1,
    col or 0
  )
  vim.wait(20)
end

local function text()
  return table.concat(lua("return vim.api.nvim_buf_get_lines(0, 0, -1, false)"), "\n")
end

local function selected()
  return lua("return require('config.features.preselect').text() or false")
end

local failures = {}
local function check(name, got, want)
  if got ~= want then
    table.insert(failures, ("%s: want %s, got %s"):format(name, vim.inspect(want), vim.inspect(got)))
  end
end

local function case(name, lines, col, keys, want_text, want_selected)
  setup(lines, 1, col)
  type_keys(keys)
  if want_text then
    check(name, text(), want_text)
  end
  if want_selected ~= nil then
    check(name .. " (selection)", selected(), want_selected)
  end
end

local line = { "local foo = bar(foo)" }

case("w selects the word under the cursor start", line, 0, "w", nil, "local")
case("w again selects the next word", line, 0, "ww", nil, "foo")
local function column()
  return lua("return vim.api.nvim_win_get_cursor(0)[2]")
end

case("3w selects three words", line, 0, "3w", nil, "local foo =")
check("3w puts the cursor on the last one", column(), 10)
case("2b selects two words", line, 12, "2b", nil, "foo =")
check("2b puts the cursor on the first one", column(), 6)
case("a count after w includes the selected word", line, 0, "w2w", nil, "local foo")
case("a count after b includes the selected word", line, 12, "b2b", nil, "foo =")
case("a count includes a selected one-char word", { "ab c" }, 3, "w2b", nil, "ab c")
case("a count past the end takes what is left", { "one two" }, 0, "9w", nil, "one two")
case("d deletes a counted selection", line, 0, "2wd", " = bar(foo)", false)

local path = { "a.b.c.d" }
case(". extends l", path, 0, "l..", nil, "a.b")
case(", shrinks by one repeat", path, 0, "l..,", nil, "a")
check(", restores the cursor", column(), 0)
case(", on the first find drops it", path, 0, "l.,", nil, false)
check(", returns to the start", column(), 0)
case(". without a further match keeps the selection", path, 0, "ld.", nil, "a.b.c.")
case("d acts on a repeated selection", path, 0, "l..d", ".c.d", false)

local tail = { "a.b.c.dd" }
case(". extends L backwards", tail, 7, "L..", nil, "c.d")
case(", shrinks a backward find", tail, 7, "L..,", nil, "d")
check(", restores the backward cursor", column(), 6)
case(", drops the first backward find", tail, 7, "L.,", nil, false)
check(", returns to the backward start", column(), 7)
case("d acts on a backward selection", tail, 7, "L..d", "a.b.d", false)
case(". stays Vim repeat without a find", { "abc" }, 0, "x.", "c", false)
case("b selects the previous word", line, 12, "b", nil, "=")
case("w after b moves forward", line, 12, "bw", nil, "bar")
case("l selects up to the char", line, 0, "l=", nil, "local foo ")
case("l again starts from the cursor", line, 0, "lolo", nil, "local f")
case("L selects back up to the char", line, 12, "L=", nil, " ")

case("d deletes the selection", line, 0, "wd", " foo = bar(foo)", false)
case("c changes the selection", line, 0, "wcmine<Esc>", "mine foo = bar(foo)", false)
case("y yanks without editing", line, 0, "wy", line[1], false)
check("y fills the register", lua([[return vim.fn.getreg('"')]]), "local")
case("p replaces the selection and keeps the register", line, 0, "wp", "REG foo = bar(foo)", false)
check("p keeps the register", lua([[return vim.fn.getreg('"')]]), "REG")
case("named register", line, 0, 'w"ay', line[1], false)
check("named register filled", lua([[return vim.fn.getreg('a')]]), "local")

case("d without a selection stays an operator", line, 0, "dl", "ocal foo = bar(foo)", false)
case("Esc drops the selection", line, 0, "w<Esc>", line[1], false)
case("another motion drops the selection", line, 0, "w$", line[1], false)
case("an edit drops the selection", line, 0, "wx", "loca foo = bar(foo)", false)
case("k inserts before the selection", line, 0, "wwkX<Esc>", "local Xfoo = bar(foo)", false)
case("a appends after the selection", line, 0, "wwaX<Esc>", "local fooX = bar(foo)", false)

case("S wraps with a bracket pair", line, 0, "wwS(", "local (foo) = bar(foo)", false)
case("S wraps with a quote", line, 0, "wwS\"", 'local "foo" = bar(foo)', false)

case("z adds the next match", { "foo food foo" }, 0, "wzcx<Esc>", "x food x")
case("z twice adds two", { "a a a a" }, 0, "wzzd", "   a")
case("Z adds all matches", { "a b a b a" }, 0, "wZcx<Esc>", "x b x b x")
case("S wraps every match", { "foo bar foo" }, 0, "wZS)", "(foo) bar (foo)")
case("z works from a visual selection", { "ab cd ab" }, 0, "vlzd", " cd ")

case("Esc drops every cursor", { "a a a" }, 0, "wZ<Esc>x", " a a", false)
case("w moves across lines", { "one", "two" }, 0, "ww", nil, "two")
case("w handles multibyte text", { "né té" }, 0, "ww", nil, "té")

-- Tab grows the current selection to the surrounding syntax node
local function tab_case(name, col, keys, want)
  setup(line, 1, col)
  lua([[vim.bo.filetype = "lua" vim.treesitter.start(0, "lua") vim.treesitter.get_parser():parse()]])
  type_keys(keys)
  check(name, text(), want)
  lua([[vim.treesitter.stop(0) vim.bo.filetype = ""]])
end

tab_case("Tab expands a word selection", 12, "w<Tab>d", "local foo = ")
tab_case("Tab expands a two-word selection", 0, "2w<Tab>d", "")
tab_case("Tab expands a partial selection", 12, "l)<Tab>d", "local foo = ")

-- special buffers keep the plain Vim keys
setup(line, 1, 0)
lua([[vim.bo.buftype = "nofile"]])
type_keys("l=")
check("l does not select in a special buffer", selected(), false)

case("l finds a Tab", { "ab\tcd" }, 0, "l<Tab>", nil, "ab")

-- z is only taken over for a selection inside one line
local function fold_case(name, keys)
  setup({ "aa", "bb", "cc" })
  type_keys(keys)
  check(name, lua("return vim.fn.foldclosed(2)"), 1)
end

fold_case("zf still folds a multiline selection", "vjzf")
fold_case("zf still folds a linewise selection", "Vjzf")

-- a count typed with text selected reaches the action
case("2z adds two cursors", { "a a a a" }, 0, "w2zd", "   a")
case("3p pastes three copies", line, 0, "w3p", "REGREGREG foo = bar(foo)")
case("2, shrinks two repeats", { "a.b.c.d.e" }, 0, "l...2,", nil, "a")
case("2, past the first repeat drops the selection", { "a.b.c.d.e" }, 0, "l..2,", nil, false)
case("2, past the first find drops the selection", path, 0, "l.2,", nil, false)
case("2k inserts twice", line, 0, "w2kX<Esc>", "XXlocal foo = bar(foo)", false)

-- with several cursors, k and a insert before and after every selection
case("k inserts before every selection", { "foo x foo" }, 0, "wzkQ<Esc>", "Qfoo x Qfoo")
case("a inserts after every selection", { "foo x foo" }, 0, "wzaQ<Esc>", "fooQ x fooQ")
case("k takes a count with several cursors", { "foo x foo" }, 0, "wZ2kQ<Esc>", "QQfoo x QQfoo")

case("a motion with nothing left keeps the selection", { "one two" }, 0, "wwwd", "one ", false)
case("a find with no match keeps the selection", line, 0, "wlzd", " foo = bar(foo)", false)

-- a key that moves and changes nothing must still drop the selection
case("a failing motion drops the selection", line, 0, "wj", nil, false)
case("d after a failing motion stays an operator", line, 0, "wjdl", "loca foo = bar(foo)", false)
case("a no-op command drops the selection", line, 0, "w<C-l>", nil, false)

-- a match at the edge of a line stops the selection on the neighbouring line
case("l stops at the end of the previous line", { "ab", "=c" }, 0, "l=", nil, "ab")
case("l stops on an empty previous line", { "ab", "", "=c" }, 0, "l=d", "=c", false)

setup({ "c=", "ab" }, 2, 1)
type_keys("L=")
check("L stops at the start of the next line", selected(), "a")

setup({ "c=", "", "ab" }, 3, 1)
type_keys("L=d")
check("L stops on an empty next line", text(), "c=\nb")

-- a match right next to the cursor counts, as with Vim's t
case("l stops before an adjacent match", { "a=b=c" }, 0, "l=", nil, "a")
case("d takes only that character", { "a=b=c" }, 0, "l=d", "=b=c", false)
case(". moves past the adjacent match", { "a=b=c" }, 0, "l=.", nil, "a=b")
case("L leaves out the cursor character", { "a=bcd" }, 4, "L=d", "a=d", false)
case("L with the match right before has nothing to select", { "a=b=c" }, 4, "L=", "a=b=c", false)

-- played from a macro, each action must run before the rest of the macro
local function macro(name, keys, want)
  setup(line, 1, 0)
  lua([[vim.fn.setreg("q", vim.keycode(...))]], keys)
  type_keys("@q")
  check("macro: " .. name, text(), want)
end

macro("c then typing", "wcX<Esc>", "X foo = bar(foo)")
macro("k then typing", "wkX<Esc>", "Xlocal foo = bar(foo)")
macro("a then typing", "waX<Esc>", "localX foo = bar(foo)")
macro("d then a motion and edit", "wd$x", " foo = bar(foo")
macro("p then a motion and edit", "wp$x", "REG foo = bar(foo")
macro("l then d", "l=d$x", "= bar(foo")
macro("Tab then d", "w<Tab>d$x", " foo = bar(foo")
macro("a motion drops the selection", "w$dl", "local foo = bar(foo")

-- with several cursors, w/b/l/L select at each of them
local cursors_line = { "foo bar foo baz qux" }
case("S after w wraps at every cursor", cursors_line, 0, "wzcX<Esc>wS)", "(X) bar (X) baz qux")
case("c after w changes at every cursor", cursors_line, 0, "wzcX<Esc>wcY<Esc>", "Y bar Y baz qux")
case("d after w deletes at every cursor", cursors_line, 0, "wzcX<Esc>wd", " bar  baz qux")
case("a after w appends at every cursor", cursors_line, 0, "wzcX<Esc>waY<Esc>", "XY bar XY baz qux")
case("l selects at every cursor", cursors_line, 0, "wzcX<Esc>l d", " bar  baz qux")

-- keys that arrive all at once, so Nvim is never idle between them
local function burst(name, keys, want)
  setup({ "foo bar baz" }, 1, 0)
  vim.rpcrequest(nvim, "nvim_input", keys)
  vim.wait(300)
  check("burst: " .. name, text(), want)
end

burst("a no-op key drops the selection", "w<C-l>dl", "fo bar baz")
burst("a second z waits for the first", "wzzd", " bar baz")

setup({ "foo bar baz" }, 1, 0)
lua([[vim.fn.setreg("q", vim.keycode("w<C-l>dl"))]])
type_keys("@q")
check("macro: a no-op key drops the selection", text(), "fo bar baz")

-- multicursor.nvim cannot replay cursors added by a macro, so the macro stops there
setup({ "foo bar foo" }, 1, 0)
lua([[vim.fn.setreg("q", vim.keycode("wzcX<Esc>"))]])
type_keys("@q")
check("macro: z stops the macro", text(), "foo bar foo")
check("macro: z leaves Normal mode", lua("return vim.fn.mode()"), "n")

-- the same find again moves on to the next match, from where the cursor is
case("l again goes to the next match", { "a=b=c=d" }, 0, "l=l=", nil, "a=b")
case("l a third time keeps going", { "a=b=c=d" }, 0, "l=l=l=", nil, "b=c")
case("L again goes to the previous match", { "a=b=c=dd" }, 7, "L=L=", nil, "c=")

-- what is on screen while still typing, before multicursor.nvim replays the edit
local function shown(rows)
  local out = lua(
    [[
    vim.cmd("redraw")
    local out = {}
    for row = 1, ... do
      local chars = {}
      for col = 1, vim.o.columns do
        chars[#chars + 1] = vim.fn.screenstring(row, col)
      end
      -- drop the cursor sign column
      out[#out + 1] = (table.concat(chars):gsub("%s+$", ""):gsub("^│ ?", ""))
    end
    return table.concat(out, "\n")
  ]],
    rows
  )
  return out
end

local function preview(name, lines, keys, want_shown)
  local want_text = want_shown:gsub("▏", "")
  setup(lines, 1, 0)
  type_keys(keys)
  check(name .. " (screen)", shown(#lines), want_shown)
  if os.getenv("DEBUG_PREVIEW") then
    print(name, lua([[local o = {} for n, ns in pairs(vim.api.nvim_get_namespaces()) do
      for _, m in ipairs(vim.api.nvim_buf_get_extmarks(0, ns, 0, -1, { details = true })) do
        o[#o+1] = ("%s r%d c%d ec=%s %s"):format(n, m[2], m[3], tostring(m[4].end_col), tostring(m[4].hl_group or (m[4].virt_text and m[4].virt_text[1][1]))) end end
      return table.concat(o, "; ") ]]))
  end
  type_keys("<Esc>")
  check(name .. " (buffer)", text(), want_text)
  check(name .. " (cleanup)", shown(#lines), want_text)
end

preview("c previews at every cursor", { "foo x foo", "foo" }, "wZcab", "ab x ab▏\nab▏")
preview("backspace updates the preview", { "foo", "foo" }, "wZcab<BS>", "a\na▏")
preview("i previews before the cursor", { "foo x foo", "foo" }, "wZyiX", "Xfoo x X▏foo\nX▏foo")
preview("a previews after the cursor", { "foo x foo", "foo" }, "wZyaX", "fXoo x fX▏oo\nfX▏oo")
preview("A previews at line end", { "foo", "foo" }, "wZyAX", "fooX\nfooX▏")
preview("k previews before every selection", { "foo x foo", "foo" }, "wZkX", "Xfoo x X▏foo\nX▏foo")
preview("a previews after every selection", { "foo x foo", "foo" }, "wZaX", "fooX x fooX▏\nfooX▏")
preview("cw hides the replaced word everywhere", { "foo x foo", "foo" }, "wZycwAB", "AB x AB▏\nAB▏")
preview("ciw hides the word from its start", { "foo x foo", "foo" }, "wZy<Right>ciwAB", "AB x AB▏\nAB▏")
preview("cursors show before anything is typed", { "foo x foo y", "foo" }, "wZc", " x ▏ y\n▏")

vim.fn.jobstop(nvim)
if #failures > 0 then
  io.stderr:write(table.concat(failures, "\n") .. "\n")
  os.exit(1)
end
print("select_spec: ok")
