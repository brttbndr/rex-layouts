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
---@field zen rex_layouts.ZenOptions

local M = {
  version = "0.1.0",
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

---Rearranges the tab that holds ctx.block_id as the named layout.
---@param ctx table the action's context
---@param name string
function M.apply(ctx, name)
  local current = current_tree(ctx)
  local ids = tree.panes(current)
  if #ids >= 2 then
    local target = M.layouts[name].build(ids, M.options)
    if not tree.same_shape(current, target) then
      for _, move in ipairs(tree.plan(target)) do
        move.side = "after"
        call("session.move_block", move)
      end
    end
  end
  return { layout = name, panes = #ids }
end

---The cycle entry after the layout the tree is in, skipping entries that
---would look the same as the tree for its number of panes.
---@param current rex_layouts.Tree?
---@param cycle string[]
---@return string
function M.next_layout(current, cycle)
  local ids = tree.panes(current)
  if #ids < 2 then
    return cycle[1]
  end
  local function shape(name)
    return M.layouts[name].build(ids, M.options)
  end
  local at = 0
  for i, name in ipairs(cycle) do
    if tree.same_shape(current, shape(name)) then
      at = i
      break
    end
  end
  for step = 1, #cycle do
    local name = cycle[(at + step - 1) % #cycle + 1]
    if not tree.same_shape(current, shape(name)) then
      return name
    end
  end
  return cycle[1]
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
  if type(o.main_ratio) ~= "number" or o.main_ratio <= 0 or o.main_ratio >= 1 then
    fail("main_ratio must be between 0 and 1")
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
---@param user? { cycle?: string[], main_ratio?: number, zen?: table, layouts?: table<string, rex_layouts.Layout> }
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

  rex.action({
    name = "layout_cycle",
    title = "Layout: Next",
    category = "Layout",
    description = "Rearrange the tab's panes as the next layout in the cycle.",
    run = function(ctx)
      return M.apply(ctx, M.next_layout(current_tree(ctx), M.options.cycle))
    end,
  })

  rex.action({
    name = "layout_zen",
    title = "Zen Pane",
    category = "Layout",
    description = "Float the pane over the tab, keeping its place. Run it again to put it back.",
    run = function(ctx)
      return zen.toggle(ctx, M.options.zen)
    end,
  })
end

return M
