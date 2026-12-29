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
  rightarrow = "→",
}

local ENTITIES = { lt = "<", gt = ">", quot = '"', ["#39"] = "'", nbsp = " ", amp = "&" }

local function unescape(text)
  return (text:gsub("&(#?%w+);", ENTITIES))
end

local function math_to_text(math)
  math = math:gsub("\\(%a+)", function(name)
    return SYMBOLS[name]
  end)

  return (math:gsub("\\([ {}_%%])", "%1"))
end

local function prose(text)
  text = text:gsub("<br%s*/?>", "\n")
  text = text:gsub("<img([^>]*)>", function(attrs)
    return ("![%s](%s)"):format(attrs:match('alt="([^"]*)"') or "", attrs:match('src="([^"]*)"') or "")
  end)

  return unescape((text:gsub("%$%$?([^$\n]+)%$%$?", math_to_text)))
end

-- fenced blocks are kept as written
local function clean(markdown)
  local out, fenced = {}, false

  for line in (markdown:gsub("\r", "") .. "\n"):gmatch("(.-)\n") do
    local fence = line:match("^%s*```") ~= nil

    if fence or fenced then
      out[#out + 1] = line
    else
      for part in (prose(line) .. "\n"):gmatch("(.-)\n") do
        out[#out + 1] = (part:gsub("%s+$", ""))
      end
    end

    if fence then
      fenced = not fenced
    end
  end

  return (table.concat(out, "\n"):gsub("\n\n\n+", "\n\n"):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function samples(html)
  local out = {}

  for kind, block in html:gmatch("challenge_sample_(%a+)_body.-<pre>(.-)</pre>") do
    block = unescape((block:gsub("<[^>]+>", ""))):gsub("\n+$", "")
    out[#out + 1] = ("## Sample %s\n\n```\n%s\n```"):format(kind == "input" and "Input" or "Output", block)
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
