-- Solution files: the whole program, with markers around the part the site lets you edit.
local M = {}

M.LANGS = {
  typescript = { ext = "ts", comment = "//" },
  go = { ext = "go", comment = "//" },
  mysql = { ext = "sql", comment = "--" },
}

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

  for lang, spec in pairs(M.LANGS) do
    -- the bare name is what files were called before the language was added
    if spec.ext == ext and (name == "-" .. lang or name == "") then
      return { track = track, slug = slug, lang = lang }
    end
  end
end

--- Writes `content` only when the file is not there yet.
---@return boolean created
function M.open_or_create(path, content)
  if vim.uv.fs_stat(path) then
    return false
  end

  -- work saved under the old name moves to the new one
  local old = path:gsub("/solution%-%a+%.(%w+)$", "/solution.%1")

  if old ~= path and vim.uv.fs_stat(old) then
    assert(vim.uv.fs_rename(old, path))
    return false
  end

  vim.fn.mkdir(vim.fs.dirname(path), "p")
  vim.fn.writefile(vim.split(content, "\n", { plain = true }), path, "b")

  return true
end

return M
