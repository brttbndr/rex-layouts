-- Runs inside a real Rex server: `rex do -s <session> spec/e2e/driver.lua lib=<dir>`.
-- lib is a directory holding a rex-layouts link to the repo. The script
-- applies every layout and a zen round trip to the session's tab, compares
-- each result with session.view, and returns the cases.

package.path = rex.args.lib .. "/?.lua;" .. rex.args.lib .. "/?/init.lua;" .. package.path

local layouts = require("rex-layouts")
local tree = require("rex-layouts.tree")
local zen = require("rex-layouts.zen")
layouts.setup({})

local function tiled()
  local _, layer = tree.find_layer(rex.session.view({}), nil)
  return tree.from_view(layer.layout)
end

local function show(t)
  if type(t) == "string" then
    return tree.short_id(t)
  end
  return ("%s%.2f(%s,%s)"):format(t.direction:sub(1, 1), t.ratio, show(t.before), show(t.after))
end

local cases = {}
local function case(name, ok, detail)
  cases[#cases + 1] = { name = name, ok = ok, detail = detail }
end

local order = tree.panes(tiled())
local ctx = { session_id = rex.session_id, block_id = order[1] }

local names = {}
for name in pairs(layouts.layouts) do
  names[#names + 1] = name
end
table.sort(names)

for _, name in ipairs(names) do
  layouts.apply(ctx, name)
  local got = tiled()
  local want = layouts.layouts[name].build(order, layouts.options)
  local same = show(got) == show(want)
  case(
    "layout " .. name,
    same,
    same and show(got) or ("got " .. show(got) .. ", want " .. show(want))
  )
end

layouts.apply(ctx, "main_vertical")
local before = show(tiled())
zen.toggle({ session_id = rex.session_id, block_id = order[2] }, layouts.options.zen)
local view = rex.session.view({})
local layers = tree.find_layer(view, order[2])
case("zen floats the pane", #layers == 2 and layers[2].kind == "floating", #layers .. " layers")
local placeholder = zen.placeholder_for(layers[1], order[2])
case("zen leaves a placeholder", placeholder ~= nil, tostring(placeholder))
zen.toggle({ session_id = rex.session_id, block_id = order[2] }, layouts.options.zen)
case("zen puts the pane back", show(tiled()) == before, show(tiled()))

-- A zen pane whose program exits takes its placeholder with it.
local short = assert(rex.session.new_split({
  anchor_id = order[1],
  direction = "horizontal",
  side = "after",
  layout = rex.layout.block({
    flavor = "com.superlogical.terminal.shell",
    options = { shell = "none", login = false, command = { "/bin/sh", "-c", "sleep 2" } },
  }),
}))
local short_id = short.block_ids[1]
zen.toggle({ session_id = rex.session_id, block_id = short_id }, layouts.options.zen)
rex.sleep(4)
local panes = tree.panes(tiled())
case("zen placeholder closes when the pane exits", #panes == #order, #panes .. " panes")

return cases
