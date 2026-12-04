-- Calls a Rex server method and raises its error. Rex API calls return nil
-- and a message instead of raising, so a failed move would otherwise go
-- unnoticed and the next move would act on the wrong tree.
--
-- session.* methods go through rex.session, which fills in session_id.

---@param method string a full method name, such as "session.move_block"
---@param args table
---@return any result
return function(method, args)
  local session_method = method:match("^session%.(.+)$")
  local result, err
  if session_method then
    result, err = rex.session[session_method](args)
  else
    result, err = rex.call(method, args)
  end
  if err ~= nil then
    error("rex-layouts: " .. method .. ": " .. tostring(err), 0)
  end
  return result
end
