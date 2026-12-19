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

-- The helpers keep the splits and move panes, so these cases compare the
-- tree's shape and the order of its panes.
local function shape(t)
  if type(t) == "string" then
    return "*"
  end
  return ("%s%.2f(%s,%s)"):format(t.direction:sub(1, 1), t.ratio, shape(t.before), shape(t.after))
end
local function ids_of(list)
  local out = {}
  for i, id in ipairs(list) do
    out[i] = tree.short_id(id)
  end
  return table.concat(out, ",")
end
local function at(id)
  return { session_id = rex.session_id, block_id = id }
end
local function helper_case(name, want_order)
  local got = tree.panes(tiled())
  case(
    name,
    ids_of(got) == ids_of(want_order),
    "got " .. ids_of(got) .. ", want " .. ids_of(want_order)
  )
end
local function focused()
  local view = rex.session.view({})
  for _, window in ipairs(view.windows) do
    if window.window_id == view.active_window_id then
      return window.focused_block_id
    end
  end
end
local o = order

layouts.apply(ctx, "main_vertical")
local main_shape = shape(tiled())
layouts.rotate(at(o[2]), 1)
helper_case("rotate_next moves panes forward", { o[4], o[1], o[2], o[3] })
case("rotate_next keeps the splits", shape(tiled()) == main_shape, shape(tiled()))
layouts.rotate(at(o[2]), -1)
helper_case("rotate_prev moves them back", o)

layouts.swap(at(o[2]), 1)
helper_case("swap_next swaps with the next pane", { o[1], o[3], o[2], o[4] })
layouts.swap(at(o[2]), -1)
helper_case("swap_prev swaps back", o)

rex.session.focus_block({ block_id = o[3] })
layouts.promote(at(o[3]))
helper_case("promote moves the pane to the main place", { o[3], o[2], o[1], o[4] })
case("promote keeps focus on the pane", focused() == o[3], tostring(focused()))
layouts.promote(at(o[3]))
helper_case("promote on the main pane swaps it with the next", { o[2], o[3], o[1], o[4] })
case("promote focuses the new main pane", focused() == o[2], tostring(focused()))
for i, id in ipairs(o) do
  local now = tree.panes(tiled())
  if now[i] ~= id then
    rex.session.swap_blocks({ block_id = now[i], other_block_id = id })
  end
end
helper_case("swaps restore the order", o)

layouts.focus_main(at(o[4]))
case("focus_main focuses the first pane", focused() == o[1], tostring(focused()))

layouts.resize_main(at(o[1]), layouts.options.main_step)
local grown = tiled()
case("main_grow grows the main pane", math.abs(grown.ratio - 0.65) < 0.02, shape(grown))
case(
  "main_grow keeps the layout",
  layouts.layout_of(grown) == "main_vertical",
  tostring(layouts.layout_of(grown))
)
layouts.resize_main(at(o[1]), -layouts.options.main_step)
case("main_shrink shrinks it back", math.abs(tiled().ratio - 0.6) < 0.02, shape(tiled()))

layouts.balance(at(o[1]))
local balanced = tiled()
case(
  "balance gives each pane a quarter",
  shape(balanced) == shape(tree.balance(balanced)) and math.abs(balanced.ratio - 0.25) < 0.02,
  shape(balanced)
)
helper_case("balance moves no pane", o)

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
