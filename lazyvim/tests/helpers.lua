-- Run a spec: nvim --headless -u NONE -l tests/<name>_spec.lua   (from lazyvim/)
package.path = "lua/?.lua;lua/?/init.lua;tests/?.lua;" .. package.path

local H = { failures = 0 }

function H.test(name, fn)
  local ok, err = xpcall(fn, debug.traceback)

  if not ok then
    H.failures = H.failures + 1
    io.write("FAIL " .. name .. "\n" .. err .. "\n")
  else
    io.write("ok   " .. name .. "\n")
  end
end

function H.eq(expected, actual)
  assert(vim.deep_equal(expected, actual), "expected " .. vim.inspect(expected) .. ", got " .. vim.inspect(actual))
end

--- Let scheduled callbacks run.
function H.flush()
  vim.wait(20)
end

--- Stand in for the processes themselves, so that the real exec module runs.
---@param respond fun(argv: string[], opts: table): table|string|false stdout, false for exit 1, or a result
function H.processes(respond)
  vim.system = function(argv, opts, on_exit)
    local answer = respond(argv, opts)

    if answer == false then
      answer = { code = 1, stderr = "boom" }
    elseif type(answer) == "string" then
      answer = { code = 0, stdout = answer }
    end

    on_exit(vim.tbl_extend("keep", answer, { code = 0, signal = 0, stdout = "", stderr = "" }))

    return {}
  end
end

function H.done()
  os.exit(H.failures == 0 and 0 or 1)
end

vim.notify = function() end

return H
