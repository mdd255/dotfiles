-- What a form field's value is (GLOSSARY.md, Field kind): "choice" (the default), "list" or "text".
-- Also the two shapes a field's items come in: "word" or { word, menu }.
local M = {}

--- The typed text as the field's value.
function M.clean(kind, value)
  -- "text" is anything, spaces included; the other kinds are names, which may hold spaces of their own
  if kind == "text" then
    return value
  end

  value = vim.trim(value)

  if kind == "list" then
    value = value:gsub("%s*,%s*", ","):gsub(",+", ","):gsub("^,", ""):gsub(",$", "")
  end

  return value
end

---@return { word: string, menu?: string }[]
function M.items(list)
  local out = {}

  for _, it in ipairs(list or {}) do
    if type(it) == "string" then
      table.insert(out, { word = it })
    elseif it.word and it.word ~= "" then
      table.insert(out, it)
    end
  end

  return out
end

--- A list's value with each entry once, ignoring case: the first spelling stays.
function M.unique(value)
  local seen, out = {}, {}

  for _, entry in ipairs(vim.split(value, ",", { trimempty = true })) do
    local key = entry:lower()

    if not seen[key] then
      seen[key] = true
      out[#out + 1] = entry
    end
  end

  return table.concat(out, ",")
end

--- The item that `value` names: as written, else ignoring case. Nil if none does.
function M.named(list, value)
  local loose

  for _, item in ipairs(M.items(list)) do
    if item.word == value then
      return item.word
    elseif item.word:lower() == value:lower() then
      loose = loose or item.word
    end
  end

  return loose
end

--- Must the value be one of the items? Elsewhere they are only offered.
function M.strict(kind)
  return (kind or "choice") == "choice"
end

--- Where the part being completed starts in the text before the cursor: a list completes its last
--- entry.
function M.segment(kind, before)
  return kind == "list" and before:match(".*,%s*()") or 1
end

--- What accepting an item puts after it: a list goes on to its next entry.
function M.suffix(kind)
  return kind == "list" and "," or ""
end

return M
