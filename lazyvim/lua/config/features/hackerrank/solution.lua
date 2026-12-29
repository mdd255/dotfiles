-- Solution files: the whole program, with markers around the part the site lets you edit.
local M = {}

-- the marker lines are never sent, so a comment prefix only has to look right in the editor
M.LANGS = {
  ada = { name = "Ada", ext = "adb", comment = "--" },
  bash = { name = "Bash", ext = "sh", comment = "#" },
  c = { name = "C", ext = "c", comment = "//" },
  clojure = { name = "Clojure", ext = "clj", comment = ";;" },
  coffeescript = { name = "CoffeeScript", ext = "coffee", comment = "#" },
  cpp = { name = "C++", ext = "cpp", comment = "//" },
  cpp14 = { name = "C++14", ext = "cpp", comment = "//" },
  cpp20 = { name = "C++20", ext = "cpp", comment = "//" },
  csharp = { name = "C#", ext = "cs", comment = "//" },
  d = { name = "D", ext = "d", comment = "//" },
  dart = { name = "Dart", ext = "dart", comment = "//" },
  elixir = { name = "Elixir", ext = "ex", comment = "#" },
  erlang = { name = "Erlang", ext = "erl", comment = "%" },
  fortran = { name = "Fortran", ext = "f90", comment = "!" },
  fsharp = { name = "F#", ext = "fs", comment = "//" },
  go = { name = "Go", ext = "go", comment = "//" },
  groovy = { name = "Groovy", ext = "groovy", comment = "//" },
  haskell = { name = "Haskell", ext = "hs", comment = "--" },
  java = { name = "Java 7", ext = "java", comment = "//" },
  java8 = { name = "Java 8", ext = "java", comment = "//" },
  java15 = { name = "Java 15", ext = "java", comment = "//" },
  javascript = { name = "JavaScript", ext = "js", comment = "//" },
  julia = { name = "Julia", ext = "jl", comment = "#" },
  kotlin = { name = "Kotlin", ext = "kt", comment = "//" },
  lua = { name = "Lua", ext = "lua", comment = "--" },
  objectivec = { name = "Objective-C", ext = "m", comment = "//" },
  ocaml = { name = "OCaml", ext = "ml", comment = "//" },
  octave = { name = "Octave", ext = "m", comment = "%" },
  pascal = { name = "Pascal", ext = "pas", comment = "//" },
  perl = { name = "Perl", ext = "pl", comment = "#" },
  php = { name = "PHP", ext = "php", comment = "//" },
  pypy3 = { name = "PyPy 3", ext = "py", comment = "#" },
  python3 = { name = "Python 3", ext = "py", comment = "#" },
  r = { name = "R", ext = "r", comment = "#" },
  racket = { name = "Racket", ext = "rkt", comment = ";;" },
  ruby = { name = "Ruby", ext = "rb", comment = "#" },
  rust = { name = "Rust", ext = "rs", comment = "//" },
  sbcl = { name = "Common Lisp", ext = "lisp", comment = ";;" },
  scala = { name = "Scala", ext = "scala", comment = "//" },
  smalltalk = { name = "Smalltalk", ext = "st", comment = '"' },
  swift = { name = "Swift", ext = "swift", comment = "//" },
  tcl = { name = "Tcl", ext = "tcl", comment = "#" },
  typescript = { name = "TypeScript", ext = "ts", comment = "//" },
  visualbasic = { name = "Visual Basic", ext = "vb", comment = "'" },
  mysql = { name = "MySQL", ext = "sql", comment = "--" },
  db2 = { name = "DB2", ext = "sql", comment = "--" },
  oracle = { name = "Oracle", ext = "sql", comment = "--" },
  tsql = { name = "MS SQL Server", ext = "sql", comment = "--" },
}

-- what a file named plain "solution.<ext>" was written in, before names carried the language
local LEGACY = { ts = "typescript", go = "go", sql = "mysql" }

function M.path(root, track, slug, lang)
  return ("%s/%s/%s/solution-%s.%s"):format(root, track, slug, lang, M.LANGS[lang].ext)
end

function M.compose(model, lang)
  local comment = M.LANGS[lang].comment

  local function piece(suffix)
    local text = model[lang .. suffix]
    return type(text) == "string" and (text:gsub("\r", ""):gsub("\n+$", "")) or ""
  end

  local parts = {}
  local head, tail = piece("_template_head"), piece("_template_tail")

  if head ~= "" then
    parts[#parts + 1] = head
  end

  vim.list_extend(parts, { comment .. " hr:begin", piece("_template"), comment .. " hr:end" })

  if tail ~= "" then
    parts[#parts + 1] = tail
  end

  return table.concat(parts, "\n") .. "\n"
end

---@return string? code, string? err
function M.extract(text, lang)
  local comment = M.LANGS[lang].comment
  local kept, seen = {}, {}

  for line in (text:gsub("\r", ""):gsub("\n$", "") .. "\n"):gmatch("(.-)\n") do
    local trimmed = vim.trim(line)

    if trimmed == comment .. " hr:begin" then
      seen[#seen + 1] = "begin"
    elseif trimmed == comment .. " hr:end" then
      seen[#seen + 1] = "end"
    else
      kept[#kept + 1] = line
    end
  end

  if table.concat(seen, " ") ~= "begin end" then
    return nil, ("Expected one '%s hr:begin' marker followed by one '%s hr:end' marker"):format(comment, comment)
  end

  return table.concat(kept, "\n") .. "\n"
end

---@return { track: string, slug: string, lang: string }? problem  nil for a file that is not a solution
function M.identify(root, path)
  if not vim.startswith(path, root .. "/") then
    return nil
  end

  local track, slug, name, ext = path:sub(#root + 2):match("^([^/]+)/([^/]+)/solution([%-%w]*)%.(%w+)$")

  if not ext then
    return nil
  end

  local lang = name == "" and LEGACY[ext] or name:match("^%-(%w+)$")

  if lang and M.LANGS[lang] and M.LANGS[lang].ext == ext then
    return { track = track, slug = slug, lang = lang }
  end
end

--- Writes `content` only when the file is not there yet.
---@return boolean created
function M.open_or_create(path, content)
  if vim.uv.fs_stat(path) then
    return false
  end

  -- work saved under the old name moves to the new one
  local lang, ext = path:match("/solution%-(%w+)%.(%w+)$")
  local old = lang and LEGACY[ext] == lang and (path:gsub("/solution%-%w+%.(%w+)$", "/solution.%1"))

  if old and vim.uv.fs_stat(old) then
    assert(vim.uv.fs_rename(old, path))
    return false
  end

  vim.fn.mkdir(vim.fs.dirname(path), "p")
  vim.fn.writefile(vim.split(content, "\n", { plain = true }), path, "b")

  return true
end

return M
