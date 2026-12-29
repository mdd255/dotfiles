-- Run from lazyvim/: nvim --headless -u NONE -l tests/mutation_spec.lua
package.path = "lua/?.lua;lua/?/init.lua;" .. package.path

local exec = require("config.utils.exec")
local utils = require("config.utils")

local ran, results, notes, changed, prompts, agree
exec.run = function(cmd, _, callback)
  table.insert(ran, table.concat(cmd, " "))
  local code = results[#ran] or 0
  callback({ code = code, signal = 0, stdout = "", stderr = code == 0 and "" or "boom" })
end
utils.confirm_dangerous = function(prompt, on_yes)
  table.insert(prompts, prompt)
  if agree then
    on_yes()
  end
end
vim.notify = function(message)
  table.insert(notes, message)
end

local function reset(codes)
  ran, results, notes, changed, prompts, agree = {}, codes or {}, {}, 0, {}, true
end

local mutation = require("config.utils.mutation")

local function spec(extra)
  return vim.tbl_extend("force", {
    notify = { title = "t" },
    changed = function()
      changed = changed + 1
    end,
    command = function(item)
      return { "rm", item }
    end,
    info = function(item)
      return "Removing " .. item
    end,
    success = function(item)
      return "Removed " .. item
    end,
    failed = function(item)
      return "Failed " .. item .. ": "
    end,
  }, extra or {})
end

-- one command per item, one refresh for the batch
reset()
mutation.apply(spec(), { "a", "b" })
assert(vim.deep_equal(ran, { "rm a", "rm b" }), vim.inspect(ran))
assert(changed == 1, "refresh once, got " .. changed)
assert(vim.deep_equal(notes, { "Removing a", "Removed a", "Removing b", "Removed b" }), vim.inspect(notes))

-- partial failure still refreshes, total failure does not
reset({ 1, 0 })
mutation.apply(spec(), { "a", "b" })
assert(changed == 1)
assert(notes[2] == "Failed a: boom\n[exit 1] $ rm a", notes[2])

reset({ 1, 1 })
mutation.apply(spec(), { "a", "b" })
assert(changed == 0)

-- a refused confirmation runs nothing
local dangerous = {
  confirm = function(items)
    return "Remove " .. #items .. "?"
  end,
}
reset()
agree = false
mutation.apply(spec(dangerous), { "a", "b" })
assert(prompts[1] == "Remove 2?" and #ran == 0 and changed == 0)

reset()
mutation.apply(spec(dangerous), { "a" })
assert(#ran == 1 and changed == 1)

-- asked values reach the command; a skipped item still counts towards the batch
local replies = {}
local asking = {
  ask = function(item, reply)
    replies[item] = reply
  end,
  command = function(item, name)
    return { "mv", item, name }
  end,
}
reset()
mutation.apply(spec(asking), { "a", "b" })
replies.a("x")
assert(vim.deep_equal(ran, { "mv a x" }) and changed == 0, "waits for every item")
replies.b(nil)
assert(#ran == 1 and changed == 1)

reset()
mutation.apply(spec(asking), { "a" })
replies.a(nil)
assert(#ran == 0 and changed == 0)

-- a mutator runs single commands that share one refresh
reset({ 0, 1 })
local run = mutation.mutator({ title = "t" }, function()
  changed = changed + 1
end)
run({ "x", "a" }, { info_label = "Doing a", success_label = "Did a", failed_label = "No a: " })
assert(changed == 1 and vim.deep_equal(notes, { "Doing a", "Did a" }), vim.inspect(notes))
run({ "x", "b" }, { success_label = "Did b", failed_label = "No b: " })
assert(changed == 1 and notes[3] == "No b: boom\n[exit 1] $ x b", notes[3])

reset()
agree = false
run({ "x", "c" }, { confirm = "Sure?", success_label = "s", failed_label = "f" })
assert(prompts[1] == "Sure?" and #ran == 0)

-- input is asked for one item at a time
reset()
mutation.apply(spec(asking), { "c", "d" })
replies.d = nil
mutation.apply(spec(asking), { "e", "f" })
assert(replies.e and not replies.f, "second prompt must wait for the first")
replies.e("x")
assert(replies.f, "then the next one opens")
replies.f(nil)
assert(changed == 1)

print("mutation_spec: ok")
