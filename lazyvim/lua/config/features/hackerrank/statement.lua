-- A challenge as Markdown lines. The text comes from the Markdown fields: body_html draws math as SVG,
-- so it is only read for the samples, which exist nowhere else.
local M = {}

local SECTIONS = {
  { "input_format", "Input Format" },
  { "constraints", "Constraints" },
  { "output_format", "Output Format" },
}

local SYMBOLS = {
  le = "≤",
  leq = "≤",
  ge = "≥",
  geq = "≥",
  lt = "<",
  gt = ">",
  ne = "≠",
  neq = "≠",
  times = "×",
  cdot = "·",
  ldots = "…",
  dots = "…",
  ["in"] = "∈",
  rightarrow = "→",
}

local ENTITIES = { lt = "<", gt = ">", quot = '"', ["#39"] = "'", nbsp = " ", amp = "&" }

local function unescape(text)
  return (text:gsub("&(#?%w+);", ENTITIES))
end

local function symbols(text)
  return (text:gsub("\\(%a+)", function(name)
    return SYMBOLS[name]
  end))
end

local function math_to_text(math)
  math = symbols(math:gsub("\\text%s*{([^}]*)}", "%1"))

  return (math:gsub("\\([ {}_%%])", "%1"))
end

-- $x$ and $$x$$ become x. Two amounts of money are not a pair: the second dollar has a digit
-- after it, or the first has one and the text between ends in a space.
local function math_spans(text)
  local out, from = {}, 1

  while true do
    local start, stop, math = text:find("%$%$?([^$\n]+)%$%$?", from)

    if not start then
      break
    end

    if text:find("^%d", stop + 1) or (math:find("^%d") and math:find("%s$")) then
      out[#out + 1] = text:sub(from, start)
      from = start + 1
    else
      out[#out + 1] = text:sub(from, start - 1) .. math_to_text(math)
      from = stop + 1
    end
  end

  out[#out + 1] = text:sub(from)

  return table.concat(out)
end

local function prose(text)
  text = text:gsub("<br%s*/?>", "\n")
  text = text:gsub("<sup>(.-)</sup>", "^%1")
  text = text:gsub("<img([^>]*)>", function(attrs)
    return ("![%s](%s)"):format(attrs:match('alt="([^"]*)"') or "", attrs:match('src="([^"]*)"') or "")
  end)
  text = math_spans(text)

  -- some statements leave the dollars off; code spans stay as written
  local parts = vim.split(text, "`", { plain = true })

  for i = 1, #parts, 2 do
    parts[i] = symbols(parts[i])
  end

  return unescape(table.concat(parts, "`"))
end

-- fenced blocks are kept as written
local function clean(markdown)
  local out, fenced = {}, false

  -- one blank line is enough between paragraphs
  local function add_prose(line)
    if line ~= "" or out[#out] ~= "" then
      out[#out + 1] = line
    end
  end

  for line in (markdown:gsub("\r", "") .. "\n"):gmatch("(.-)\n") do
    -- a block opened and closed on one line is kept as written, and opens nothing
    local inline = line:match("^%s*```.-```") ~= nil
    local fence = not inline and line:match("^%s*```") ~= nil

    if inline or fence or fenced then
      out[#out + 1] = line
    else
      for part in (prose(line) .. "\n"):gmatch("(.-)\n") do
        add_prose((part:gsub("%s+$", "")))
      end
    end

    if fence then
      fenced = not fenced
    end
  end

  return (table.concat(out, "\n"):gsub("^%s+", ""):gsub("%s+$", ""))
end

-- one section's own markup, so that nothing is taken from the next one
local function sample(body)
  body = body:gsub("<style[^>]*>.-</style>", ""):gsub("<svg[^>]*>.-</svg>", "")

  local block = body:match("<pre[^>]*>(.-)</pre>")

  if block then
    return "```\n" .. unescape((block:gsub("<[^>]+>", ""))):gsub("%s+$", "") .. "\n```"
  end

  -- written as paragraphs, or as a picture
  local images = {}
  local text = body:gsub("<img[^>]*>", function(tag)
    images[#images + 1] = prose(tag)
    return ""
  end)

  text = text:gsub("<(%a+)[^>]*></%1>", ""):gsub("<br%s*/?>%s*", "\n"):gsub("</p>%s*", "\n"):gsub("<[^>]+>", "")
  text = vim.trim(unescape(text))

  if text ~= "" then
    table.insert(images, 1, "```\n" .. text .. "\n```")
  end

  return table.concat(images, "\n\n")
end

local function samples(html)
  local out, marks, from = {}, {}, 1

  while true do
    local start, stop, kind = html:find("challenge_sample_(%a+)_body[^>]*>", from)

    if not start then
      break
    end

    marks[#marks + 1] = { start = start, stop = stop, kind = kind }
    from = stop + 1
  end

  for i, mark in ipairs(marks) do
    local body = html:sub(mark.stop + 1, marks[i + 1] and marks[i + 1].start - 1 or #html)
    -- the next section opens with its wrapper and title
    body = body:gsub("<div class=['\"]challenge_[%a_]+['\"]>.*$", ""):gsub("<[^>]*$", "")

    local text = sample(body)

    if text ~= "" then
      out[#out + 1] = ("## Sample %s\n\n%s"):format(mark.kind == "input" and "Input" or "Output", text)
    end
  end

  return out
end

---@return string[]
function M.render(model)
  local parts = { "# " .. (model.name or model.slug or "") }

  local function add(text, title)
    local body = clean(text or "")

    if body ~= "" then
      parts[#parts + 1] = title and ("## " .. title .. "\n\n" .. body) or body
    end
  end

  add(model.problem_statement)

  for _, section in ipairs(SECTIONS) do
    add(model[section[1]], section[2])
  end

  vim.list_extend(parts, samples(model.body_html or ""))

  return vim.split(table.concat(parts, "\n\n"), "\n", { plain = true })
end

return M
