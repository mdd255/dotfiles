-- Runs a solution file on this machine against typed input. Nothing is sent to HackerRank.
local result = require("config.features.hackerrank.result")
local solution = require("config.features.hackerrank.solution")

local M = {}

M.opts = { run_ms = 10000, compile_ms = 60000 }

local function interpreted(program, ...)
  local args = { ... }

  return function(path)
    return nil, vim.list_extend({ program }, vim.list_extend(vim.deepcopy(args), { path }))
  end
end

local function compiled(...)
  local command = { ... }

  return function(path, dir)
    local binary = dir .. "/program"
    return vim.list_extend(vim.deepcopy(command), { "-o", binary, path }), { binary }
  end
end

--- Each gives the command that compiles, if any, and the one that runs.
local RUNNERS = {
  -- bun first, as the templates import types as values, which node refuses
  typescript = function(path)
    return nil, vim.fn.executable("bun") == 1 and { "bun", "run", path } or { "node", path }
  end,
  javascript = interpreted("node"),
  python3 = interpreted("python3"),
  pypy3 = interpreted("python3"),
  ruby = interpreted("ruby"),
  go = compiled("go", "build"),
  c = compiled("gcc", "-O2"),
  cpp = compiled("g++", "-O2"),
  cpp14 = compiled("g++", "-O2", "-std=c++14"),
  cpp20 = compiled("g++", "-O2", "-std=c++20"),
}

local running = false

function M.busy()
  return running
end

---@param on_done fun(err?: string, lines?: string[]) called exactly once
function M.run(lang, path, input, on_done)
  local runner = RUNNERS[lang]

  if not runner then
    return on_done(("Cannot run %s locally"):format(solution.LANGS[lang].name))
  end

  local dir = vim.fn.tempname()
  local compile, command = runner(path, dir)
  local program = (compile or command)[1]

  if vim.fn.executable(program) == 0 then
    return on_done(program .. " is not installed")
  end

  vim.fn.mkdir(dir, "p")
  running = true

  local function finish(model)
    running = false
    vim.fn.delete(dir, "rf")
    model.status = 1
    on_done(nil, result.custom_lines(model))
  end

  local function start(argv, opts, then_)
    opts.cwd, opts.text = dir, true
    vim.system(argv, opts, vim.schedule_wrap(then_))
  end

  local function execute()
    -- the site's templates write their answer here, and print only what they log
    local answer = dir .. "/output"
    local opts = { stdin = input .. "\n", env = { OUTPUT_PATH = answer }, timeout = M.opts.run_ms }

    start(command, opts, function(done)
      local file = io.open(answer)
      local written = file and file:read("*a")

      if file then
        file:close()
      end

      local message = done.code == 124 and "Time limit exceeded" or (done.code ~= 0 or done.signal ~= 0) and "Runtime Error"

      finish({
        testcase_message = { message or "Success" },
        stdout = { written or done.stdout },
        stdout_debug = { written and done.stdout or nil },
        stderr = { done.stderr },
      })
    end)
  end

  if not compile then
    return execute()
  end

  start(compile, { timeout = M.opts.compile_ms }, function(done)
    if done.code ~= 0 then
      local why = done.code == 124 and "The compiler timed out" or done.stderr
      return finish({ compilemessage = why })
    end

    execute()
  end)
end

return M
