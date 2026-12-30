-- One image: what docker calls it, and its row and preview in the resource list.
local M = {}

local function tag_of(img)
  return img.Tag or "latest"
end

local function named(img)
  return img.Repository and img.Repository ~= "<none>"
end

--- What `docker` commands take: repository and tag, else the id (`repo:latest` would be another image).
function M.ref(img)
  return (named(img) and img.Tag ~= "<none>") and (img.Repository .. ":" .. tag_of(img)) or img.ID
end

--- The short name: the reference without its registry and owner.
local function label(img)
  if not named(img) then
    return img.ID
  end

  local parts = vim.split(img.Repository, "/")
  return parts[#parts] .. ":" .. tag_of(img)
end

local function preview(img)
  return table.concat({
    "ID:           " .. img.ID,
    "Repository:   " .. img.Repository,
    "Tag:          " .. img.Tag,
    "Size:         " .. img.Size,
    "Date:         " .. img.CreatedSince .. " (" .. img.CreatedAt .. ")",
  }, "\n")
end

---@param record table as `docker images` answers; cached, so left alone
function M.item(record)
  local item = vim.tbl_extend("force", record, {
    Repository = record.Repository or "N/A",
    Tag = record.Tag or "N/A",
    Size = record.Size or "N/A",
  })

  item.text = string.format("%-25s %-9s %s", label(item), item.Size, item.CreatedSince or "")
  item.preview = { text = preview(item), ft = "yaml" }

  return item
end

function M.format(item)
  return {
    { string.format("%-25s", label(item)), "Function" },
    { string.format("%-9s", item.Size or ""), "Text" },
    { item.CreatedSince or "", "Text" },
  }
end

return M
