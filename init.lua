-- rex-layouts: tiling layouts and a zen pane for Rex.
-- https://github.com/brttbndr/rex-layouts
--
-- Rex keeps each tab's panes in a tree of splits and has no layout presets.
-- This module describes a layout as a function from the tab's panes to a
-- target tree, and rebuilds the tab's tree to match it with
-- session.move_block. Every pane keeps running.

local M = {}

M.version = "0.1.0"

local opts = {
  cycle = { "main_vertical", "dwindle", "even_horizontal" },
  main_ratio = 0.6,
  zen = {
    -- Where the zen pane floats, as { x, y, w, h } fractions of the tab.
    bounds = { 0.05, 0.03, 0.9, 0.94 },
    -- Text the placeholder shows under the pane's title.
    hint = "run Zen Pane again to put it back",
    -- 24-bit colors for the placeholder text. The default is Dracula.
    colors = { title = "#bd93f9", text = "#f8f8f2", hint = "#6272a4" },
  },
}

-- Trees ----------------------------------------------------------------------
--
-- A target tree is a pane ID (a string), or a split:
--   { direction = "horizontal" | "vertical", ratio = 0..1, before, after }
-- "horizontal" puts before on the left; "vertical" puts it on top. ratio is
-- the share of the space that before gets, as in Rex's own layouts.

function M.split(direction, ratio, before, after)
  return { direction = direction, ratio = ratio, before = before, after = after }
end

-- Lays out ids[i..j] in a row (horizontal) or column (vertical) of equal
-- sizes. Each split gives its first pane 1/(panes left) of the space.
function M.even(ids, direction, i, j)
  i, j = i or 1, j or #ids
  if i == j then return ids[i] end
  return M.split(direction, 1 / (j - i + 1), ids[i], M.even(ids, direction, i + 1, j))
end

-- Layouts --------------------------------------------------------------------
--
-- A layout is { title = "...", build = function(ids, opts) return tree end }.
-- build gets the pane IDs in the order Rex lists them (left to right, top to
-- bottom) and must return a tree whose panes read in that same order, so
-- switching layouts never shuffles panes. It is only called with 2 or more.

M.layouts = {
  even_vertical = {
    title = "Even Vertical",
    build = function(ids) return M.even(ids, "vertical") end,
  },
  even_horizontal = {
    title = "Even Horizontal",
    build = function(ids) return M.even(ids, "horizontal") end,
  },
  main_vertical = {
    title = "Main Vertical",
    build = function(ids, o)
      return M.split("horizontal", o.main_ratio, ids[1], M.even(ids, "vertical", 2))
    end,
  },
  main_horizontal = {
    title = "Main Horizontal",
    build = function(ids, o)
      return M.split("vertical", o.main_ratio, ids[1], M.even(ids, "horizontal", 2))
    end,
  },
  -- Each pane takes half of the space left, alternating left/right and
  -- top/bottom, toward the bottom right: 1/2, 1/4, 1/8 ... XMonad's Spiral
  -- turns back around instead, which would reorder the panes.
  dwindle = {
    title = "Dwindle",
    build = function(ids)
      local function step(i, direction)
        if i == #ids then return ids[i] end
        local turn = direction == "horizontal" and "vertical" or "horizontal"
        return M.split(direction, 0.5, ids[i], step(i + 1, turn))
      end
      return step(1, "horizontal")
    end,
  },
}

-- Adds or replaces a layout. Call it before or after setup.
function M.register(name, layout)
  assert(type(name) == "string" and name:match("^[%l%d_]+$"),
    "layout names use lowercase letters, digits, and underscores")
  assert(type(layout) == "table" and type(layout.build) == "function",
    "a layout needs a build function")
  M.layouts[name] = layout
  if M._registered then M._define(name) end
end

-- Rex's view -----------------------------------------------------------------

-- Raises the error from a Rex call that failed. Rex calls return nil and a
-- message instead of raising.
local function must(what, result, err)
  if err ~= nil then error("rex-layouts: " .. what .. ": " .. tostring(err), 0) end
  return result
end

-- Returns the tab's layers that hold block_id, and the layer it is in.
local function find_layer(block_id)
  local view = must("session.view", rex.session.view {})
  local active
  for _, window in ipairs(view.windows or {}) do
    for _, layer in ipairs(window.layers or {}) do
      for _, b in ipairs(layer.blocks or {}) do
        if b.block_id == block_id then return window.layers, layer end
      end
    end
    if window.window_id == view.active_window_id then active = window.layers end
  end
  if active then return active, active[1] end
end

-- Converts Rex's layout node to a target tree.
local function from_view(node)
  if node == nil then return nil end
  if node.block_id ~= nil then return node.block_id end
  local s = node.split
  return M.split(s.direction, s.ratio, from_view(s.before), from_view(s.after))
end

function M.panes(tree, out)
  out = out or {}
  if type(tree) == "string" then
    table.insert(out, tree)
  elseif tree ~= nil then
    M.panes(tree.before, out)
    M.panes(tree.after, out)
  end
  return out
end

-- True when two trees have the same splits, ignoring which pane is where.
function M.same_shape(a, b)
  if type(a) == "string" or type(b) == "string" then
    return type(a) == type(b)
  end
  return a.direction == b.direction
    and math.abs(a.ratio - b.ratio) < 0.02
    and M.same_shape(a.before, b.before)
    and M.same_shape(a.after, b.after)
end

-- Building -------------------------------------------------------------------

local function first_pane(tree)
  if type(tree) == "string" then return tree end
  return first_pane(tree.before)
end

-- Rebuilds the tab's tree as target. At each split, the first pane of the
-- after side moves next to the first pane of the before side, which already
-- holds the split's whole space. Moving a pane closes the split it left, so
-- the new tree grows inside the first pane's old place and replaces the old
-- tree once every pane has moved. No pane is detached on the way.
function M.realize(target)
  if type(target) == "string" then return end
  must("session.move_block", rex.session.move_block {
    block_id = first_pane(target.after),
    anchor_block_id = first_pane(target.before),
    direction = target.direction,
    side = "after",
    ratio = target.ratio,
  })
  M.realize(target.before)
  M.realize(target.after)
end

local function build(name, ids)
  local layout = M.layouts[name]
  if layout == nil then error("rex-layouts: no layout named " .. name, 0) end
  return layout.build(ids, opts)
end

local function apply(ctx, name)
  local _, tiled = find_layer(ctx.block_id)
  local current = tiled and from_view(tiled.layout)
  local ids = M.panes(current)
  if #ids >= 2 then
    local target = build(name, ids)
    if not M.same_shape(current, target) then M.realize(target) end
  end
  return { layout = name, panes = #ids }
end

-- Returns the cycle entry after the current layout, skipping entries that
-- build the same shape as the current tree for this many panes.
function M.next_layout(current, cycle)
  local ids = M.panes(current)
  if #ids < 2 then return cycle[1] end
  local at = 0
  for i, name in ipairs(cycle) do
    if M.same_shape(current, build(name, ids)) then at = i; break end
  end
  for step = 1, #cycle do
    local name = cycle[(at + step - 1) % #cycle + 1]
    if not M.same_shape(current, build(name, ids)) then return name end
  end
  return cycle[1]
end

-- Zen ------------------------------------------------------------------------
--
-- Floats a pane over its tab and leaves a placeholder pane in its place.
-- Splitting the pane and then floating it leaves the placeholder in exactly
-- its spot. On the way back the pane splits the placeholder's spot, and
-- closing the placeholder gives the pane the whole spot again. Nothing is
-- kept in Lua, so zen survives "rex config reload". The idea comes from the
-- zen action in LockeAG/rex-config.

-- A placeholder's label is this prefix and the zen pane's short ID, the last
-- six hex digits of its ID, the same short form Rex uses.
local PLACEHOLDER = "zen · "

local function short_id(block_id)
  return (block_id:gsub("[^%x]", "")):sub(-6)
end

local function rgb(hex)
  local r, g, b = hex:match("^#?(%x%x)(%x%x)(%x%x)$")
  if not r then return "39" end
  return ("38;2;%d;%d;%d"):format(tonumber(r, 16), tonumber(g, 16), tonumber(b, 16))
end

-- The placeholder's program draws a centered note and redraws it when the
-- pane is resized. It waits in "sleep & wait" because sh runs a signal trap
-- only once the command it waits on returns, and wait returns at once.
local PLACEHOLDER_SCRIPT = [[
title=$1 hint=$2 c_title=$3 c_text=$4 c_hint=$5
line() {
  col=$(( (cols - ${#2}) / 2 + 1 )); [ "$col" -lt 1 ] && col=1
  printf '\033[%d;%dH\033[%sm%s\033[0m' "$1" "$col" "$3" "$2"
}
draw() {
  size=$(stty size 2>/dev/null) || size="24 80"
  rows=${size% *}; cols=${size#* }; mid=$(( rows / 2 ))
  printf '\033[?25l\033[2J'
  line $(( mid - 1 )) "zen" "1;$c_title"
  line "$mid" "$title is floating" "$c_text"
  line $(( mid + 2 )) "$hint" "$c_hint"
}
trap draw WINCH
trap 'exit 0' HUP TERM
draw
while :; do sleep 3600 & wait $!; kill $! 2>/dev/null; done
]]

local function placeholder_for(tiled, block_id)
  for _, b in ipairs(tiled.blocks or {}) do
    if b.label == PLACEHOLDER .. short_id(block_id) then return b.block_id end
  end
end

local function owner_of(layers, label)
  local short = label:sub(#PLACEHOLDER + 1)
  for i = 2, #layers do
    for _, b in ipairs(layers[i].blocks or {}) do
      if short_id(b.block_id) == short then return b.block_id end
    end
  end
end

local function zen_in(ctx)
  local z = opts.zen
  local t = rex.block.call("com.superlogical.terminal", "title", { block_id = ctx.block_id })
  local title = t and t.title ~= nil and t.title ~= "" and t.title or "a pane"
  must("session.new_split", rex.session.new_split {
    anchor_id = ctx.block_id,
    direction = "horizontal",
    side = "after",
    layout = rex.layout.block {
      flavor = "com.superlogical.terminal.shell",
      label = PLACEHOLDER .. short_id(ctx.block_id),
      options = {
        shell = "none",
        login = false,
        command = {
          "/bin/sh", "-c", PLACEHOLDER_SCRIPT, "zen", title, z.hint,
          rgb(z.colors.title), rgb(z.colors.text), rgb(z.colors.hint),
        },
      },
    },
  })
  must("session.float_block", rex.session.float_block { block_id = ctx.block_id, bounds = z.bounds })
  rex.session.focus_block { block_id = ctx.block_id }
  return { zen = true }
end

local function zen_out(ctx, tiled)
  local anchor = placeholder_for(tiled, ctx.block_id)
  if anchor == nil then
    -- The placeholder was closed: put the pane back at the end.
    local ids = M.panes(from_view(tiled.layout))
    if #ids == 0 then error("rex-layouts: the tab has no tiled pane to return to", 0) end
    anchor = ids[#ids]
  end
  must("session.move_block", rex.session.move_block {
    block_id = ctx.block_id,
    anchor_block_id = anchor,
    direction = "horizontal",
    side = "after",
  })
  if anchor == placeholder_for(tiled, ctx.block_id) then
    rex.call("block.close", { session_id = ctx.session_id, block_id = anchor })
  end
  rex.session.focus_block { block_id = ctx.block_id }
  return { zen = false }
end

local function zen(ctx)
  local layers, layer = find_layer(ctx.block_id)
  if layer == nil then return end
  if layer.kind ~= "tiled" then return zen_out(ctx, layers[1]) end
  for _, b in ipairs(layer.blocks or {}) do
    local label = b.label or ""
    if b.block_id == ctx.block_id and label:sub(1, #PLACEHOLDER) == PLACEHOLDER then
      -- Zen on a placeholder brings back the pane it holds a place for.
      local owner = owner_of(layers, label)
      if owner == nil then return end
      return zen_out({ session_id = ctx.session_id, block_id = owner }, layer)
    end
  end
  return zen_in(ctx)
end

-- Setup ----------------------------------------------------------------------

local function merge(into, from)
  for k, v in pairs(from or {}) do
    if type(v) == "table" and type(into[k]) == "table" and #v == 0 then
      merge(into[k], v)
    else
      into[k] = v
    end
  end
end

function M._define(name)
  local layout = M.layouts[name]
  rex.action {
    name = "layout_" .. name,
    title = "Layout: " .. (layout.title or name),
    category = "Layout",
    run = function(ctx) return apply(ctx, name) end,
  }
end

-- Registers the actions. All options are optional:
--   cycle       layout names that layout_cycle steps through
--   main_ratio  share of the tab the main pane gets in main_* layouts
--   layouts     extra layouts, { name = { title = ..., build = ... } }
--   zen         { bounds = {x, y, w, h}, hint = "...", colors = {...} }
function M.setup(user)
  user = user or {}
  for name, layout in pairs(user.layouts or {}) do M.register(name, layout) end
  user.layouts = nil
  merge(opts, user)
  for _, name in ipairs(opts.cycle) do
    assert(M.layouts[name], "rex-layouts: cycle names unknown layout " .. name)
  end

  for name in pairs(M.layouts) do M._define(name) end
  M._registered = true

  rex.action {
    name = "layout_cycle",
    title = "Layout: Next",
    category = "Layout",
    description = "Rearrange the tab's panes as the next layout in the cycle.",
    run = function(ctx)
      local _, tiled = find_layer(ctx.block_id)
      local current = tiled and from_view(tiled.layout)
      return apply(ctx, M.next_layout(current, opts.cycle))
    end,
  }

  rex.action {
    name = "layout_zen",
    title = "Zen Pane",
    category = "Layout",
    description = "Float the pane over the tab, keeping its place. Run it again to put it back.",
    run = zen,
  }
end

return M
