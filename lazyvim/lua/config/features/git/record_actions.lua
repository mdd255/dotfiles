-- The actions of a listed record (a PR, a run). One that changes something is described as data:
--   argv(record, answer)  the command
--   ask?(record, reply)   what to ask for first; no answer, or an empty one, cancels
--   allow_empty?          an empty answer is one, such as clearing a body
--   confirm?              prompt for a dangerous one, `%s` is the record's label
--   info?, success        notifications, followed by the record's label
--   failed                notification, followed by the error
--   kind?                 what it makes stale, when not the list's kind (see change.lua)
-- Others have a `run(record)` of their own.

--- Give every described action its `run`.
---@param kind "remote"|"runs" what a change of these records makes stale
---@param actions table[]
---@return table[] actions
return function(kind, actions)
  for _, action in ipairs(actions) do
    if action.argv then
      action.run = function(record)
        local function send(answer)
          record.repo.change(action.kind or kind, action.argv(record, answer), {
            confirm = action.confirm and action.confirm:format(record.label),
            info_label = action.info and (action.info .. record.label .. "..."),
            success_label = action.success .. record.label,
            failed_label = action.failed,
          })
        end

        if not action.ask then
          send()
          return
        end

        action.ask(record, function(answer)
          if answer and (answer ~= "" or action.allow_empty) then
            send(answer)
          end
        end)
      end
    end
  end

  return actions
end
