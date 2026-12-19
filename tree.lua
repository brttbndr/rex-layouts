-- Pure functions on split trees and Rex views. Nothing here calls Rex.

---@alias rex_layouts.Direction "horizontal"|"vertical"

---A pane ID, or a split of two trees.
---@alias rex_layouts.Tree string|rex_layouts.Split

---@class rex_layouts.Split
---@field direction rex_layouts.Direction "horizontal" puts before on the left; "vertical" puts it on top.
---@field ratio number The share of the space that before gets, between 0 and 1.
---@field before rex_layouts.Tree
---@field after rex_layouts.Tree

---One session.move_block call.
---@class rex_layouts.Move
---@field block_id string
---@field anchor_block_id string
---@field direction rex_layouts.Direction
---@field ratio number

local M = {}

---@param direction rex_layouts.Direction
---@param ratio number
---@param before rex_layouts.Tree
---@param after rex_layouts.Tree
---@return rex_layouts.Split
function M.split(direction, ratio, before, after)
  return { direction = direction, ratio = ratio, before = before, after = after }
end

---Lays out ids[i..j] in a row or column of equal sizes. Each split gives its
---first pane 1/(panes left) of its space, so every pane gets the same share.
---ids can hold trees too, such as the rows of a grid.
---@param ids rex_layouts.Tree[]
---@param direction rex_layouts.Direction
---@param i? integer first index, default 1
---@param j? integer last index, default #ids
---@return rex_layouts.Tree
function M.even(ids, direction, i, j)
  i, j = i or 1, j or #ids
  if i == j then
    return ids[i]
  end
  return M.split(direction, 1 / (j - i + 1), ids[i], M.even(ids, direction, i + 1, j))
end

---Lists a tree's panes in order: left to right, top to bottom.
---@param tree rex_layouts.Tree?
---@return string[]
function M.panes(tree, out)
  out = out or {}
  if type(tree) == "string" then
    out[#out + 1] = tree
  elseif tree ~= nil then
    M.panes(tree.before, out)
    M.panes(tree.after, out)
  end
  return out
end

---Ratios closer than this count as equal, since Rex rounds them.
M.TOLERANCE = 0.02

---True when two trees have the same splits, ignoring which pane is where.
---@param a rex_layouts.Tree?
---@param b rex_layouts.Tree?
---@return boolean
function M.same_shape(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then
    return type(a) == type(b)
  end
  return a.direction == b.direction
    and math.abs(a.ratio - b.ratio) < M.TOLERANCE
    and M.same_shape(a.before, b.before)
    and M.same_shape(a.after, b.after)
end

---True when two trees have the same splits and the same pane in each place,
---whatever their ratios.
---@param a rex_layouts.Tree?
---@param b rex_layouts.Tree?
---@return boolean
function M.same_places(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then
    return a == b
  end
  return a.direction == b.direction
    and M.same_places(a.before, b.before)
    and M.same_places(a.after, b.after)
end

---@param tree rex_layouts.Tree
---@return string
function M.first_pane(tree)
  if type(tree) == "string" then
    return tree
  end
  return M.first_pane(tree.before)
end

---The moves that turn a tab's tree into target, in order.
---
---At each split, the first pane of the after side moves next to the first
---pane of the before side, which by then holds the split's whole space.
---Moving a pane closes the split it left, so the new tree grows in the first
---pane's old place and replaces the old tree once every pane has moved.
---@param target rex_layouts.Tree
---@return rex_layouts.Move[]
function M.plan(target, out)
  out = out or {}
  if type(target) == "table" then
    out[#out + 1] = {
      block_id = M.first_pane(target.after),
      anchor_block_id = M.first_pane(target.before),
      direction = target.direction,
      ratio = target.ratio,
    }
    M.plan(target.before, out)
    M.plan(target.after, out)
  end
  return out
end

---One session.resize_pane call. The two panes pick the split: Rex resizes
---the innermost split in direction that has before_block_id on its before
---side and after_block_id on its after side.
---@class rex_layouts.Resize
---@field direction rex_layouts.Direction
---@field before_block_id string
---@field after_block_id string
---@field ratio number

---The resizes that give a tree target's ratios. The two trees must have the
---same places (see same_places). Splits already within TOLERANCE are left.
---@param current rex_layouts.Tree
---@param target rex_layouts.Tree
---@return rex_layouts.Resize[]
function M.resizes(current, target, out)
  out = out or {}
  if type(current) == "table" and type(target) == "table" then
    if math.abs(current.ratio - target.ratio) >= M.TOLERANCE then
      out[#out + 1] = {
        direction = target.direction,
        before_block_id = M.first_pane(target.before),
        after_block_id = M.first_pane(target.after),
        ratio = target.ratio,
      }
    end
    M.resizes(current.before, target.before, out)
    M.resizes(current.after, target.after, out)
  end
  return out
end

---A copy of the tree where every pane gets the same area: each split gives
---its before side the before side's share of the split's panes. bspwm calls
---this balancing.
---@param tree rex_layouts.Tree
---@return rex_layouts.Tree
function M.balance(tree)
  if type(tree) ~= "table" then
    return tree
  end
  local before = #M.panes(tree.before)
  local ratio = before / (before + #M.panes(tree.after))
  return M.split(tree.direction, ratio, M.balance(tree.before), M.balance(tree.after))
end

---The swaps that move every pane step places along ids, wrapping around,
---as pairs of pane IDs. step is 1 or -1. With step 1, ids[1] ends up where
---ids[2] was and the last pane ends up where ids[1] was.
---@param ids string[]
---@param step 1|-1
---@return string[][]
function M.rotation(ids, step)
  local out = {}
  local n = #ids
  if step > 0 then
    -- The last pane swaps its way down to the first place.
    for i = n - 1, 1, -1 do
      out[#out + 1] = { ids[n], ids[i] }
    end
  else
    -- The first pane swaps its way up to the last place.
    for i = 2, n do
      out[#out + 1] = { ids[1], ids[i] }
    end
  end
  return out
end

---The index of id in ids, or nil.
---@param ids string[]
---@param id string?
---@return integer?
function M.index(ids, id)
  for i, v in ipairs(ids) do
    if v == id then
      return i
    end
  end
end

---@param node table a layout node from session.view
---@return rex_layouts.Tree
local function convert(node)
  if node.block_id ~= nil then
    return node.block_id
  end
  local s = node.split
  return M.split(s.direction, s.ratio, convert(s.before), convert(s.after))
end

---Converts a layer's layout from session.view into a tree. A layer with no
---panes has no layout.
---@param node table?
---@return rex_layouts.Tree?
function M.from_view(node)
  return node and convert(node)
end

---Finds the window in a session.view that holds block_id, and the layer it
---is in. Without a match, returns the active window and its tiled layer.
---@param view table the result of session.view
---@param block_id string?
---@return table? layers the window's layers, tiled layer first
---@return table? layer
function M.find_layer(view, block_id)
  local active
  for _, window in ipairs(view.windows or {}) do
    for _, layer in ipairs(window.layers or {}) do
      for _, b in ipairs(layer.blocks or {}) do
        if b.block_id == block_id then
          return window.layers, layer
        end
      end
    end
    if window.window_id == view.active_window_id then
      active = window.layers
    end
  end
  if active then
    return active, active[1]
  end
end

---The last six hex digits of an ID, the short form Rex itself uses.
---@param id string
---@return string
function M.short_id(id)
  return (id:gsub("[^%x]", "")):sub(-6)
end

return M
