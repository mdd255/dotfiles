package.path = "tests/?.lua;" .. package.path
local H = require("helpers")

local fetches = { ps = 0, images = 0 }
local terminals, picks, answers = {}, {}, {}
local failing = false

package.loaded["config.utils.exec"] = {
  query = function(cmd, _, callback)
    fetches[cmd[2]] = fetches[cmd[2]] + 1
    callback({})
  end,
  exec_async = function(_, opts)
    local hook = opts.on_success

    if failing then
      hook = opts.on_failure
    end

    if hook then
      hook()
    end
  end,
}
package.loaded["config.utils.editor"] = {
  term_cmd = function(argv, opts)
    terminals[#terminals + 1] = { argv = argv, on_exit = opts and opts.on_exit }
  end,
}
package.loaded["config.utils.input"] = {
  HL = {},
  custom_input = function(_, _, callback)
    callback("alpine")
  end,
  confirm_dangerous = function(_, run)
    run()
  end,
}
package.loaded["config.utils.form"] = {
  form = function(spec)
    spec.on_submit({ tag = "app", dockerfile = "Dockerfile" })
  end,
}
package.loaded["config.utils.picker"] = {
  parse_json_lines = function() end,
  menu_picker = function(items, on_select)
    picks[#picks + 1] = items
    local wanted = table.remove(answers, 1)

    for _, item in ipairs(items) do
      if item.text == wanted then
        on_select(item)
      end
    end
  end,
}

local resources = require("config.features.docker.resources")
local change = require("config.features.docker.change")
local commands = require("config.features.docker.commands")

--- What has to be fetched again after `act`, starting from both lists cached.
local function stale_after(act)
  local function load_both()
    resources.containers.load(function() end, { args = { "-a" } })
    resources.images.load(function() end)
    H.flush()
  end

  load_both()
  local before = vim.deepcopy(fetches)
  act()
  load_both()

  return { containers = fetches.ps > before.ps, images = fetches.images > before.images }
end

local CONTAINERS = { containers = true, images = false }
local IMAGES = { containers = false, images = true }
local BOTH = { containers = true, images = true }
local NEITHER = { containers = false, images = false }

local words = { success_label = "ok", failed_label = "no" }

H.test("a change drops the kind it names, then reopens", function()
  for kind, expected in pairs({ containers = CONTAINERS, images = IMAGES, both = BOTH }) do
    local reopened = 0

    H.eq(
      expected,
      stale_after(function()
        change.run(
          kind,
          { "docker", "x" },
          vim.tbl_extend("error", words, {
            reopen = function()
              reopened = reopened + 1
            end,
          })
        )
      end)
    )
    H.eq(1, reopened)
  end
end)

H.test("an unknown kind is refused", function()
  H.eq(false, (pcall(change.changed, "volumes")))
end)

--- Runs a command that opens a terminal; nothing is stale until the job has exited.
local function terminal(act)
  terminals = {}
  H.eq(NEITHER, stale_after(act))

  return stale_after(terminals[1].on_exit or function() end)
end

H.test("build and pull leave images stale once the terminal job exits", function()
  H.eq(IMAGES, terminal(commands.docker_build))
  H.eq(IMAGES, terminal(commands.docker_pull))
end)

H.test("each prune drops what it removes", function()
  local cases = {
    ["dangling images"] = IMAGES,
    ["all unused images"] = IMAGES,
    ["stopped containers"] = CONTAINERS,
    ["system (all unused)"] = BOTH,
  }

  for text, expected in pairs(cases) do
    answers = { text }
    H.eq(expected, terminal(commands.docker_prune))
  end
end)

H.test("compose up can change both, attached or detached", function()
  answers = { "up --build" }
  H.eq(BOTH, terminal(commands.docker_compose_up))

  answers = { "up --build --detach" }
  H.eq(BOTH, stale_after(commands.docker_compose_up))
end)

H.test("compose down changes containers", function()
  answers = { "down" }
  H.eq(CONTAINERS, stale_after(commands.docker_compose_down))
end)

H.test("a failed compose may have changed things too", function()
  failing = true
  answers = { "up --detach" }
  H.eq(BOTH, stale_after(commands.docker_compose_up))
  answers = { "down" }
  H.eq(CONTAINERS, stale_after(commands.docker_compose_down))
  failing = false
end)

H.done()
