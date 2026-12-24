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

function M.system_async(cmd, notify_opts, err_msg, parse_fn, run_opts)
  return function(callback)
    M.run(cmd, run_opts or {}, function(result)
      if result.code ~= 0 then
        local msg = err_msg

        if result.stderr and result.stderr ~= "" then
          msg = msg .. ": " .. result.stderr
        end

        vim.notify(msg, vim.log.levels.ERROR, notify_opts)
        callback(nil)
        return
      end
      callback(parse_fn(result.stdout))
    end)
  end
end

function M.safe_json_decode(str, err_label, notify_opts)
  local ok, data = pcall(vim.json.decode, str or "[]")

  if not ok or type(data) ~= "table" then
    vim.notify(err_label, vim.log.levels.ERROR, notify_opts)
    return nil
  end

  return data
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

--- exec_async for commands that change what a picker shows: reports under `notify`
--- and calls `changed` after every success, so no action can forget to.
---@param notify table vim.notify opts
---@param changed fun()
function M.mutator(notify, changed)
  return function(cmd, opts)
    M.exec_async(cmd, vim.tbl_extend("error", opts, { notify = notify, on_success = changed }))
  end
end

return M
