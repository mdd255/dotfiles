local M = {}

M.notify_opts = { title = " Docker" }

function M.format_ports(str)
  str = str or "N/A"
  local result = {}
  local seen = {}

  for port in str:gmatch("(%d+/tcp)") do
    if not seen[port] then
      seen[port] = true
      table.insert(result, port)
    end
  end

  local ports = table.concat(result, ", ")
  return ports
end

-- Runs `on_done` once after `n` commands have finished (success or failure),
-- if at least one succeeded. Returns per-command on_success/on_failure hooks.
function M.once_after(n, on_done)
  local pending, any_ok = n, false

  local function finish(ok)
    any_ok = any_ok or ok
    pending = pending - 1

    if pending == 0 and any_ok then
      on_done()
    end
  end

  return function()
    finish(true)
  end, function()
    finish(false)
  end
end

function M.image_label(img)
  if img.Repository and img.Repository ~= "<none>" then
    local tag = (img.Tag and img.Tag ~= "<none>") and img.Tag or "latest"
    local labels = vim.split(img.Repository, "/")
    return labels[#labels] .. ":" .. tag
  end

  return img.ID
end

function M.image_ref(img)
  if img.Repository and img.Repository ~= "<none>" then
    local tag = (img.Tag and img.Tag ~= "<none>") and img.Tag or "latest"
    return img.Repository .. ":" .. tag
  end

  return img.ID
end

return M
