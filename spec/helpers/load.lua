-- Makes require("rex-layouts") and require("rex-layouts.<file>") load the
-- files in the repo root, the way Rex does from ~/.config/rex/rex-layouts,
-- whatever the checkout's directory is called. Returns fresh(), which loads
-- a new copy of the module, since setup keeps state.

local root = (debug.getinfo(1, "S").source:sub(2):match("^(.*)/spec/helpers/") or ".")

local function search(name)
  local file
  if name == "rex-layouts" then
    file = root .. "/init.lua"
  else
    local sub = name:match("^rex%-layouts%.([%w_]+)$")
    file = sub and (root .. "/" .. sub .. ".lua")
  end
  if not file then
    return nil
  end
  local chunk, err = loadfile(file)
  if not chunk then
    error(err)
  end
  return chunk
end

local searchers = package.loaders or package.searchers
table.insert(searchers, 2, search)

return function()
  for name in pairs(package.loaded) do
    if name == "rex-layouts" or name:match("^rex%-layouts%.") then
      package.loaded[name] = nil
    end
  end
  return require("rex-layouts")
end
