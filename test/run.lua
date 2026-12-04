-- Unit tests for rex-layouts, run with: lua test/run.lua
-- A fake rex global keeps one tab's split tree and changes it the way Rex's
-- session.move_block does, so the builder can be checked against many
-- starting trees without a Rex server.

local failures, passed = 0, 0
local function check(cond, msg)
  if cond then passed = passed + 1 else failures = failures + 1; print("FAIL: " .. msg) end
end

-- Fake Rex ---------------------------------------------------------------------

local tree -- Rex view node: { block_id = id } or { split = { direction, ratio, before, after } }
local actions = {}
local moves = 0

local function leaf(id) return { block_id = id } end
local function node(direction, ratio, before, after)
  return { split = { direction = direction, ratio = ratio, before = before, after = after } }
end

-- Removes the leaf for id; its parent split is replaced by the sibling.
local function remove(n, id)
  if n.block_id then return n.block_id ~= id and n or nil end
  local b, a = remove(n.split.before, id), remove(n.split.after, id)
  if b == nil then return a end
  if a == nil then return b end
  n.split.before, n.split.after = b, a
  return n
end

-- Replaces the anchor's leaf with a split of the anchor and the moved pane.
local function insert(n, anchor, id, direction, ratio)
  if n.block_id then
    if n.block_id ~= anchor then return n end
    return node(direction, ratio or 0.5, leaf(anchor), leaf(id))
  end
  n.split.before = insert(n.split.before, anchor, id, direction, ratio)
  n.split.after = insert(n.split.after, anchor, id, direction, ratio)
  return n
end

local function blocks(n, out)
  out = out or {}
  if n.block_id then table.insert(out, { block_id = n.block_id }) else
    blocks(n.split.before, out); blocks(n.split.after, out)
  end
  return out
end

rex = {
  action = function(a) actions[a.name] = a end,
  session = {
    view = function()
      return { active_window_id = "w", windows = { {
        window_id = "w",
        layers = { { kind = "tiled", layout = tree, blocks = blocks(tree) } },
      } } }
    end,
    move_block = function(args)
      assert(args.side == "after", "tests only use side = after")
      moves = moves + 1
      tree = remove(tree, args.block_id)
      tree = insert(tree, args.anchor_block_id, args.block_id, args.direction, args.ratio)
      return {}
    end,
  },
}

package.path = "./?.lua;" .. package.path
local L = dofile("init.lua")
L.setup {}

-- Helpers ----------------------------------------------------------------------

local function ids(n)
  local t = {}
  for i = 1, n do t[i] = "p" .. i end
  return t
end

local function to_target(n)
  if n.block_id then return n.block_id end
  local s = n.split
  return L.split(s.direction, s.ratio, to_target(s.before), to_target(s.after))
end

local function equal(a, b)
  if type(a) ~= type(b) then return false end
  if type(a) == "string" then return a == b end
  return a.direction == b.direction and math.abs(a.ratio - b.ratio) < 1e-9
    and equal(a.before, b.before) and equal(a.after, b.after)
end

local function show(t)
  if type(t) == "string" then return t end
  return ("%s%.2f(%s,%s)"):format(t.direction:sub(1, 1), t.ratio, show(t.before), show(t.after))
end

-- A random tree over the given panes, in that order.
local function random_tree(list, i, j)
  i, j = i or 1, j or #list
  if i == j then return leaf(list[i]) end
  local cut = math.random(i, j - 1)
  local dir = math.random() < 0.5 and "horizontal" or "vertical"
  return node(dir, math.random(1, 9) / 10, random_tree(list, i, cut), random_tree(list, cut + 1, j))
end

local function run(name)
  return actions[name].run({ block_id = "p1", session_id = "s" })
end

-- Tests ------------------------------------------------------------------------

-- Every layout, from many random starting trees, ends as exactly its target,
-- with the panes in their original order.
math.randomseed(42)
for name, layout in pairs(L.layouts) do
  for n = 2, 7 do
    for _ = 1, 25 do
      tree = random_tree(ids(n))
      local before = L.panes(to_target(tree))
      run("layout_" .. name)
      local got = to_target(tree)
      local want = layout.build(before, { main_ratio = 0.6 })
      check(equal(got, want), ("%s n=%d: got %s want %s"):format(name, n, show(got), show(want)))
      check(table.concat(L.panes(got), ",") == table.concat(before, ","),
        ("%s n=%d kept pane order"):format(name, n))
    end
  end
end

-- Even layouts give every pane the same share.
local function shares(t, size, out)
  out = out or {}
  if type(t) == "string" then out[t] = size; return out end
  shares(t.before, size * t.ratio, out)
  shares(t.after, size * (1 - t.ratio), out)
  return out
end
for n = 2, 7 do
  for id, share in pairs(shares(L.layouts.even_vertical.build(ids(n)), 1)) do
    check(math.abs(share - 1 / n) < 1e-9, ("even n=%d: %s gets %f"):format(n, id, share))
  end
end

-- Dwindle halves the space at each step and alternates direction.
do
  local d = L.layouts.dwindle.build(ids(4))
  check(show(d) == "h0.50(p1,v0.50(p2,h0.50(p3,p4)))", "dwindle shape: " .. show(d))
end

-- Applying the layout already on screen moves nothing.
tree = random_tree(ids(4))
run("layout_main_vertical")
moves = 0
run("layout_main_vertical")
check(moves == 0, "re-applying the current layout made " .. moves .. " moves")

-- The cycle visits each layout in turn and never repeats a shape in a row.
for n = 2, 6 do
  tree = random_tree(ids(n))
  local last
  for step = 1, 6 do
    local before = to_target(tree)
    local result = run("layout_cycle")
    check(not L.same_shape(before, to_target(tree)),
      ("cycle n=%d step %d (%s) changed the layout"):format(n, step, result.layout))
    if n >= 4 and last then
      local order = { main_vertical = "dwindle", dwindle = "even_horizontal", even_horizontal = "main_vertical" }
      check(order[last] == result.layout, ("cycle n=%d: %s after %s"):format(n, result.layout, last))
    end
    last = result.layout
  end
end

-- A single pane is left alone.
tree = leaf("p1")
moves = 0
run("layout_cycle")
check(moves == 0 and tree.block_id == "p1", "one pane: no moves")

-- register adds a layout and its action; bad layouts are rejected.
L.register("columns_reversed", {
  title = "Test",
  build = function(list) return L.even(list, "horizontal") end,
})
check(actions.layout_columns_reversed ~= nil, "register defines an action after setup")
check(not pcall(L.register, "Bad-Name", { build = function() end }), "register rejects bad names")
check(not pcall(L.register, "nobuild", {}), "register rejects layouts without build")

print(("%d passed, %d failed"):format(passed, failures))
os.exit(failures == 0 and 0 or 1)
