local M = {}

--- vim.system with the callback already scheduled onto the main loop.
---@param cmd string[]
---@param opts? vim.SystemOpts
---@param callback fun(result: vim.SystemCompleted)
function M.run(cmd, opts, callback)
  if type(opts) == "function" then
    callback, opts = opts, {}
  end

  local ok, proc = pcall(vim.system, cmd, opts or {}, function(result)
    vim.schedule(function()
      callback(result)
    end)
  end)

  -- spawn failure (e.g. executable not found) throws synchronously: report it as a failed result
  if not ok then
    local err = proc
    vim.schedule(function()
      callback({ code = -1, signal = 0, stdout = "", stderr = tostring(err) })
    end)
    return nil
  end

  return proc
end

-- what a parser is given is the raw output; it answers nil, and maybe why, when it cannot use it
local PARSERS = {
  text = vim.trim,
  lines = function(out)
    local lines = {}

    for line in out:gmatch("[^\r\n]+") do
      lines[#lines + 1] = line
    end

    return lines
  end,
  json = function(out)
    local data = vim.json.decode(out, { luanil = { object = true, array = true } })

    if type(data) ~= "table" then
      return nil, "not a JSON object or list"
    end

    return data
  end,
  -- one JSON value per line, as `docker --format '{{json .}}'` prints
  json_lines = function(out)
    local values, skipped = {}, 0

    for line in out:gmatch("[^\r\n]+") do
      local ok, value = pcall(vim.json.decode, line)

      if ok and value then
        values[#values + 1] = value
      else
        skipped = skipped + 1
      end
    end

    if skipped > 0 then
      vim.notify(skipped .. " malformed JSON line(s) skipped", vim.log.levels.DEBUG, { title = "json_lines" })
    end

    return values
  end,
}

---@class QueryOpts
---@field parse? "text"|"lines"|"json"|"json_lines"|fun(stdout: string): any, string? default "text", which is trimmed
---@field cwd? string
---@field stdin? string

--- Read something from a command. Reports nothing: the caller has the reason.
---@param cmd string[]
---@param opts QueryOpts
---@param callback fun(value: any, err?: string) `value` is nil only on failure; empty output is a value
function M.query(cmd, opts, callback)
  local parse = opts.parse or "text"
  parse = PARSERS[parse] or parse

  M.run(cmd, { cwd = opts.cwd, stdin = opts.stdin, text = true }, function(result)
    if result.code ~= 0 then
      local detail = vim.trim(result.stderr or "")
      callback(nil, detail ~= "" and detail or ("exit " .. result.code))
      return
    end

    local ok, value, err = pcall(parse, result.stdout or "")

    if not ok then
      callback(nil, tostring(value))
    elseif value == nil then
      callback(nil, err or "unexpected output")
    else
      callback(value)
    end
  end)
end

function M.exec_async(cmd, opts)
  opts = vim.tbl_extend("keep", opts or {}, {
    notify = { title = "CMD" },
    info_label = nil,
    success_label = "Command executed",
    failed_label = "Command failed: ",
    suppress_notify = false,
  })

  if opts.info_label then
    vim.notify(opts.info_label, vim.log.levels.INFO, opts.notify)
  end

  M.run(cmd, { env = opts.env, timeout = opts.timeout, cwd = opts.cwd }, function(cmd_result)
    if cmd_result.code == 0 then
      local message = opts.success_label or ""

      if cmd_result.stdout and cmd_result.stdout ~= "" then
        message = message .. "\n" .. cmd_result.stdout
      end

      if not opts.suppress_notify then
        vim.notify(message, vim.log.levels.INFO, opts.notify)
      end

      if opts.on_success then
        opts.on_success()
      end
    else
      local parts = {}

      for _, stream in ipairs({ cmd_result.stderr, cmd_result.stdout }) do
        local t = vim.trim(stream or "")

        if t ~= "" then
          table.insert(parts, t)
        end
      end

      local detail = #parts > 0 and table.concat(parts, "\n") or "unknown error"

      local reason = cmd_result.signal and cmd_result.signal ~= 0 and (" signal " .. cmd_result.signal) or ""

      vim.notify(
        string.format(
          "%s%s\n[exit %s%s] $ %s",
          opts.failed_label,
          detail,
          tostring(cmd_result.code),
          reason,
          table.concat(cmd, " ")
        ),
        vim.log.levels.ERROR,
        opts.notify
      )

      if opts.on_failure then
        opts.on_failure()
      end
    end
  end)
end

return M
