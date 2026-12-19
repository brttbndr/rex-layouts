-- rex-layouts: tiling layouts and a zen pane for Rex.
-- https://github.com/brttbndr/rex-layouts

local base = ...
local tree = require(base .. ".tree")
local call = require(base .. ".call")
local zen = require(base .. ".zen")

---@class rex_layouts.ZenOptions
---@field bounds number[] where the zen pane floats, as { x, y, w, h } fractions of the tab
---@field hint string the placeholder's last line
---@field colors { title: string, text: string, hint: string } placeholder colors, "#rrggbb"

---@class rex_layouts.Options
---@field cycle string[] layouts that layout_cycle steps through
---@field main_ratio number share of the tab the main pane gets in main_* layouts
---@field main_step number how much layout_main_grow and layout_main_shrink change the main pane's share
---@field zen rex_layouts.ZenOptions

local M = {
  version = "0.2.0",
  split = tree.split,
  even = tree.even,
}

---@type table<string, rex_layouts.Layout>
M.layouts = {}
for name, layout in pairs(require(base .. ".layouts")) do
  M.layouts[name] = layout
end

---@return rex_layouts.Options
local function defaults()
  return {
    cycle = { "main_vertical", "dwindle", "even_horizontal" },
    main_ratio = 0.6,
    main_step = 0.05,
    zen = {
      bounds = { 0.05, 0.03, 0.9, 0.94 },
      hint = "run Zen Pane again to put it back",
      colors = { title = "#bd93f9", text = "#f8f8f2", hint = "#6272a4" },
    },
  }
end

---@type rex_layouts.Options
M.options = defaults()

local set_up = false

-- Actions that aren't layouts. A layout can't take one of these names, since
-- its action would replace the helper's.
local HELPERS = {
  cycle = true,
  cycle_prev = true,
  zen = true,
  rotate_next = true,
  rotate_prev = true,
  swap_next = true,
  swap_prev = true,
  promote = true,
  focus_main = true,
  main_grow = true,
  main_shrink = true,
  balance = true,
}

local function define(name)
  rex.action({
    name = "layout_" .. name,
    title = "Layout: " .. M.layouts[name].title,
    category = "Layout",
    run = function(ctx)
      return M.apply(ctx, name)
    end,
  })
end

---Adds or replaces a layout, and its layout_<name> action once setup has run.
---@param name string lowercase letters, digits, and underscores
---@param layout rex_layouts.Layout
function M.register(name, layout)
  if type(name) ~= "string" or not name:match("^[%l%d_]+$") then
    error("rex-layouts: layout names use lowercase letters, digits, and underscores", 2)
  end
  if HELPERS[name] then
    error("rex-layouts: layout name " .. name .. " is taken by the layout_" .. name .. " action", 2)
  end
  if type(layout) ~= "table" or type(layout.build) ~= "function" then
    error("rex-layouts: layout " .. name .. " needs a build function", 2)
  end
  M.layouts[name] = { title = layout.title or name, build = layout.build }
  if set_up then
    define(name)
  end
end

---Returns the tab's tiled tree, or nil for a tab with no tiled panes.
local function current_tree(ctx)
  local _, layer = tree.find_layer(call("session.view", {}), ctx.block_id)
  return layer and tree.from_view(layer.layout)
end

---Turns the tab's tree into target. When only ratios differ, it resizes
---splits; otherwise it moves panes.
---@param current rex_layouts.Tree
---@param target rex_layouts.Tree
local function arrange(current, target)
  if tree.same_places(current, target) then
    for _, resize in ipairs(tree.resizes(current, target)) do
      call("session.resize_pane", resize)
    end
    return
  end
  for _, move in ipairs(tree.plan(target)) do
    move.side = "after"
    call("session.move_block", move)
  end
end

---Rearranges the tab that holds ctx.block_id as the named layout.
---@param ctx table the action's context
---@param name string
function M.apply(ctx, name)
  local current = current_tree(ctx)
  local ids = tree.panes(current)
  if #ids >= 2 then
    arrange(current, M.layouts[name].build(ids, M.options))
  end
  return { layout = name, panes = #ids }
end

---The cycle entry after the layout the tree is in, or before it when step
---is -1, skipping entries that would look the same as the tree for its
---number of panes. A tree in none of the cycle's layouts goes to the first
---entry, or the last when stepping back.
---@param current rex_layouts.Tree?
---@param cycle string[]
---@param step? 1|-1 default 1
---@return string
function M.next_layout(current, cycle, step)
  step = step or 1
  local n = #cycle
  local at = step > 0 and 0 or n + 1
  local function entry(k)
    return cycle[(at + step * k - 1) % n + 1]
  end
  local ids = tree.panes(current)
  if #ids < 2 then
    return entry(1)
  end
  local function shape(name)
    return M.layouts[name].build(ids, M.options)
  end
  for i, name in ipairs(cycle) do
    if tree.same_shape(current, shape(name)) then
      at = i
      break
    end
  end
  for k = 1, n do
    if not tree.same_shape(current, shape(entry(k))) then
      return entry(k)
    end
  end
  return cycle[1]
end

---The name of the layout the tree has the shape of, looking in the cycle
---first and then at every layout by name; nil when none matches.
---@param current rex_layouts.Tree?
---@return string?
function M.layout_of(current)
  local ids = tree.panes(current)
  if #ids < 2 then
    return nil
  end
  local names = {}
  for name in pairs(M.layouts) do
    names[#names + 1] = name
  end
  table.sort(names)
  for _, list in ipairs({ M.options.cycle, names }) do
    for _, name in ipairs(list) do
      if tree.same_shape(current, M.layouts[name].build(ids, M.options)) then
        return name
      end
    end
  end
end

---Swaps two panes. Focus stays with the pane that had it.
local function swap(a, b)
  call("session.swap_blocks", { block_id = a, other_block_id = b })
end

---Moves every pane one place along the tab's reading order, wrapping
---around, and keeps the layout. tmux calls this rotate-window.
---@param ctx table the action's context
---@param step 1|-1
function M.rotate(ctx, step)
  local ids = tree.panes(current_tree(ctx))
  for _, pair in ipairs(tree.rotation(ids, step)) do
    swap(pair[1], pair[2])
  end
  return { panes = #ids }
end

---Swaps the pane with the next pane in reading order, or the previous one
---when step is -1, wrapping around. tmux calls this swap-pane.
---@param ctx table the action's context
---@param step 1|-1
function M.swap(ctx, step)
  local ids = tree.panes(current_tree(ctx))
  local i = tree.index(ids, ctx.block_id)
  if i == nil or #ids < 2 then
    return { panes = #ids }
  end
  local other = ids[(i - 1 + step) % #ids + 1]
  swap(ctx.block_id, other)
  return { panes = #ids, swapped = other }
end

---Swaps the pane with the main pane, the first in reading order, and
---focuses the new main pane. On the main pane, swaps it with the second
---pane. dwm calls this zoom; XMonad calls it swapMaster.
---@param ctx table the action's context
function M.promote(ctx)
  local ids = tree.panes(current_tree(ctx))
  local i = tree.index(ids, ctx.block_id)
  if i == nil or #ids < 2 then
    return { panes = #ids }
  end
  if i > 1 then
    swap(ctx.block_id, ids[1])
    return { panes = #ids, main = ctx.block_id }
  end
  swap(ids[1], ids[2])
  call("session.focus_block", { block_id = ids[2] })
  return { panes = #ids, main = ids[2] }
end

---Focuses the main pane, the first in reading order.
---@param ctx table the action's context
function M.focus_main(ctx)
  local ids = tree.panes(current_tree(ctx))
  if ids[1] ~= nil then
    call("session.focus_block", { block_id = ids[1] })
  end
  return { panes = #ids, main = ids[1] }
end

---Changes the share of the tab's outermost split by delta, between 0.1 and
---0.9. When the tab has a layout that main_ratio shapes, main_ratio changes
---too, so cycling back to that layout keeps the new share.
---@param ctx table the action's context
---@param delta number
function M.resize_main(ctx, delta)
  local current = current_tree(ctx)
  local ids = tree.panes(current)
  if type(current) ~= "table" then
    return { panes = #ids }
  end
  local ratio = math.min(0.9, math.max(0.1, current.ratio + delta))
  local target = tree.split(current.direction, ratio, current.before, current.after)
  local name = M.layout_of(current)
  arrange(current, target)
  if name then
    local opts = {}
    for k, v in pairs(M.options) do
      opts[k] = v
    end
    opts.main_ratio = ratio
    if tree.same_shape(target, M.layouts[name].build(ids, opts)) then
      M.options.main_ratio = ratio
    end
  end
  return { panes = #ids, ratio = ratio }
end

---Gives every pane in the tab the same area, keeping the splits. bspwm
---calls this balancing.
---@param ctx table the action's context
function M.balance(ctx)
  local current = current_tree(ctx)
  if type(current) == "table" then
    arrange(current, tree.balance(current))
  end
  return { panes = #tree.panes(current) }
end

local function fail(msg)
  error("rex-layouts: " .. msg, 3)
end

local function check_options(o)
  if type(o.cycle) ~= "table" or #o.cycle == 0 then
    fail("cycle must list at least one layout")
  end
  for _, name in ipairs(o.cycle) do
    if M.layouts[name] == nil then
      fail("cycle names unknown layout " .. tostring(name))
    end
  end
  if o.main_ratio <= 0 or o.main_ratio >= 1 then
    fail("main_ratio must be between 0 and 1")
  end
  if o.main_step <= 0 or o.main_step >= 0.5 then
    fail("main_step must be between 0 and 0.5")
  end
  local b = o.zen.bounds
  if type(b) ~= "table" or #b ~= 4 then
    fail("zen.bounds must be { x, y, w, h }")
  end
  for i = 1, 4 do
    if type(b[i]) ~= "number" or b[i] < 0 or b[i] > 1 then
      fail("zen.bounds values must be fractions between 0 and 1")
    end
  end
  if b[1] + b[3] > 1 or b[2] + b[4] > 1 then
    fail("zen.bounds must fit inside the tab")
  end
end

-- Copies user options over the defaults. Tables with keys merge; lists
-- replace. Unknown keys are errors, so a typo doesn't pass silently.
local function merge(into, from, path)
  for k, v in pairs(from) do
    local where = path .. tostring(k)
    if into[k] == nil then
      fail("unknown option " .. where)
    elseif type(v) == "table" and type(into[k]) == "table" and #into[k] == 0 then
      merge(into[k], v, where .. ".")
    elseif type(v) ~= type(into[k]) then
      fail(("option %s must be a %s"):format(where, type(into[k])))
    else
      into[k] = v
    end
  end
end

---Registers the layout actions. Call it once from init.lua.
---@param user? { cycle?: string[], main_ratio?: number, main_step?: number, zen?: table, layouts?: table<string, rex_layouts.Layout> }
function M.setup(user)
  user = user or {}
  for name, layout in pairs(user.layouts or {}) do
    M.register(name, layout)
  end
  local o = defaults()
  local rest = {}
  for k, v in pairs(user) do
    if k ~= "layouts" then
      rest[k] = v
    end
  end
  merge(o, rest, "")
  check_options(o)
  M.options = o

  for name in pairs(M.layouts) do
    define(name)
  end
  set_up = true

  local function helper(name, title, description, run)
    rex.action({
      name = "layout_" .. name,
      title = title,
      category = "Layout",
      description = description,
      run = run,
    })
  end

  helper(
    "cycle",
    "Layout: Next",
    "Rearrange the tab's panes as the next layout in the cycle.",
    function(ctx)
      return M.apply(ctx, M.next_layout(current_tree(ctx), M.options.cycle))
    end
  )
  helper(
    "cycle_prev",
    "Layout: Previous",
    "Rearrange the tab's panes as the previous layout in the cycle.",
    function(ctx)
      return M.apply(ctx, M.next_layout(current_tree(ctx), M.options.cycle, -1))
    end
  )
  helper(
    "rotate_next",
    "Layout: Rotate Panes Forward",
    "Move every pane one place forward, keeping the layout. The last pane becomes the first.",
    function(ctx)
      return M.rotate(ctx, 1)
    end
  )
  helper(
    "rotate_prev",
    "Layout: Rotate Panes Back",
    "Move every pane one place back, keeping the layout. The first pane becomes the last.",
    function(ctx)
      return M.rotate(ctx, -1)
    end
  )
  helper(
    "swap_next",
    "Layout: Swap With Next Pane",
    "Swap the pane with the next one.",
    function(ctx)
      return M.swap(ctx, 1)
    end
  )
  helper(
    "swap_prev",
    "Layout: Swap With Previous Pane",
    "Swap the pane with the previous one.",
    function(ctx)
      return M.swap(ctx, -1)
    end
  )
  helper(
    "promote",
    "Layout: Promote to Main",
    "Swap the pane with the main pane. On the main pane, swap it with the next one.",
    M.promote
  )
  helper("focus_main", "Layout: Focus Main Pane", "Focus the first pane in the tab.", M.focus_main)
  helper("main_grow", "Layout: Grow Main Pane", "Give the main pane more of the tab.", function(ctx)
    return M.resize_main(ctx, M.options.main_step)
  end)
  helper(
    "main_shrink",
    "Layout: Shrink Main Pane",
    "Give the main pane less of the tab.",
    function(ctx)
      return M.resize_main(ctx, -M.options.main_step)
    end
  )
  helper(
    "balance",
    "Layout: Balance",
    "Give every pane the same area, keeping the splits.",
    M.balance
  )
  helper(
    "zen",
    "Zen Pane",
    "Float the pane over the tab, keeping its place. Run it again to put it back.",
    function(ctx)
      return zen.toggle(ctx, M.options.zen)
    end
  )
end

return M
