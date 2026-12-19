-- A fake rex global holding one tab, for specs.
--
-- It keeps the tab's layers in session.view's own format and changes them
-- the way Rex 1.0 does: moving a pane closes the split it left, splitting a
-- pane puts the new pane beside it, floating a pane gives it a new floating
-- layer, and a floating layer that empties goes away. The spec fixtures,
-- recorded from Rex, check that the format matches.

local Fake = {}
Fake.__index = Fake

local function leaf(id)
  return { block_id = id }
end

---Builds a view layout node from a compact tree: a pane ID, or
---{ "h" | "v", ratio, before, after }.
function Fake.node(t)
  if type(t) == "string" then
    return leaf(t)
  end
  return {
    split = {
      direction = t[1] == "h" and "horizontal" or "vertical",
      ratio = t[2],
      before = Fake.node(t[3]),
      after = Fake.node(t[4]),
    },
  }
end

---Builds a view layout node from one of the module's trees.
function Fake.from_tree(t)
  if type(t) == "string" then
    return leaf(t)
  end
  return {
    split = {
      direction = t.direction,
      ratio = t.ratio,
      before = Fake.from_tree(t.before),
      after = Fake.from_tree(t.after),
    },
  }
end

---The reverse of node, for comparing trees in specs.
function Fake.compact(n)
  if n == nil then
    return nil
  end
  if n.block_id then
    return n.block_id
  end
  local s = n.split
  return { s.direction:sub(1, 1), s.ratio, Fake.compact(s.before), Fake.compact(s.after) }
end

-- Removes the pane from a node; a split left with one side becomes that side.
local function remove(n, id)
  if n == nil then
    return nil, false
  end
  if n.block_id then
    if n.block_id == id then
      return nil, true
    end
    return n, false
  end
  local b, found_b = remove(n.split.before, id)
  local a, found_a = remove(n.split.after, id)
  if b == nil then
    return a, found_b or found_a
  end
  if a == nil then
    return b, found_b or found_a
  end
  n.split.before, n.split.after = b, a
  return n, found_b or found_a
end

local function contains(n, id)
  if n == nil then
    return false
  end
  if n.block_id then
    return n.block_id == id
  end
  return contains(n.split.before, id) or contains(n.split.after, id)
end

-- Replaces the anchor's leaf with a split of the anchor and the new node.
local function insert(n, anchor, new, direction, side, ratio)
  if n.block_id then
    if n.block_id ~= anchor then
      return n
    end
    local before, after = n, new
    if side == "before" then
      before, after = new, n
    end
    return {
      split = { direction = direction, ratio = ratio or 0.5, before = before, after = after },
    }
  end
  n.split.before = insert(n.split.before, anchor, new, direction, side, ratio)
  n.split.after = insert(n.split.after, anchor, new, direction, side, ratio)
  return n
end

-- Renames the leaves a and b to each other.
local function swap(n, a, b)
  if n == nil then
    return
  end
  if n.block_id then
    if n.block_id == a then
      n.block_id = b
    elseif n.block_id == b then
      n.block_id = a
    end
    return
  end
  swap(n.split.before, a, b)
  swap(n.split.after, a, b)
end

-- The innermost split in direction with a on its before side and b on its
-- after side, the way session.resize_pane picks one.
local function border(n, direction, a, b)
  if n == nil or n.block_id then
    return nil
  end
  local s = n.split
  local inner = border(s.before, direction, a, b) or border(s.after, direction, a, b)
  if inner then
    return inner
  end
  if s.direction == direction and contains(s.before, a) and contains(s.after, b) then
    return s
  end
end

local function each_leaf(n, fn)
  if n == nil then
    return
  end
  if n.block_id then
    fn(n.block_id)
  else
    each_leaf(n.split.before, fn)
    each_leaf(n.split.after, fn)
  end
end

---@param tiled any compact tree for the tiled layer, or nil for none
function Fake.new(tiled)
  local self = setmetatable({}, Fake)
  self.layers = { { kind = "tiled", layout = tiled and Fake.node(tiled) or nil } }
  self.labels = {}
  self.titles = {}
  self.calls = {}
  self.actions = {}
  self.fail = {}
  self.next_id = 0
  self.focused = nil
  return self
end

---Starts from a recorded session.view fixture.
function Fake.from_view(view)
  local self = Fake.new()
  local window = view.windows[1]
  self.layers = window.layers
  for _, layer in ipairs(self.layers) do
    for _, b in ipairs(layer.blocks or {}) do
      self.labels[b.block_id] = b.label
    end
    layer.blocks = nil
  end
  self.focused = window.focused_block_id
  return self
end

function Fake:tiled()
  return Fake.compact(self.layers[1].layout)
end

function Fake:floating()
  local out = {}
  for i = 2, #self.layers do
    each_leaf(self.layers[i].layout, function(id)
      out[#out + 1] = id
    end)
  end
  return out
end

function Fake:count(method)
  local n = 0
  for _, c in ipairs(self.calls) do
    if c.method == method then
      n = n + 1
    end
  end
  return n
end

function Fake:record(method, args)
  self.calls[#self.calls + 1] = { method = method, args = args }
  if self.fail[method] then
    return nil, self.fail[method]
  end
end

function Fake:view()
  local layers = {}
  for _, layer in ipairs(self.layers) do
    local blocks = {}
    each_leaf(layer.layout, function(id)
      blocks[#blocks + 1] = { block_id = id, label = self.labels[id] or "shell" }
    end)
    layers[#layers + 1] =
      { kind = layer.kind, layout = layer.layout, blocks = blocks, bounds = layer.bounds }
  end
  return {
    active_window_id = "window:1",
    windows = { { window_id = "window:1", focused_block_id = self.focused, layers = layers } },
  }
end

-- Takes a pane out of whichever layer holds it, dropping emptied floating layers.
function Fake:take(id)
  for i = #self.layers, 1, -1 do
    local layer = self.layers[i]
    if contains(layer.layout, id) then
      layer.layout = remove(layer.layout, id)
      if layer.layout == nil and i > 1 then
        table.remove(self.layers, i)
      end
      return true
    end
  end
  return false
end

function Fake:place(anchor, node, direction, side, ratio)
  for _, layer in ipairs(self.layers) do
    if contains(layer.layout, anchor) then
      layer.layout = insert(layer.layout, anchor, node, direction, side, ratio)
      return true
    end
  end
  return false
end

---Installs this fake as the global rex.
function Fake:install()
  local fake = self
  local session = {
    view = function()
      local _, err = fake:record("session.view", {})
      if err then
        return nil, err
      end
      return fake:view()
    end,
    move_block = function(a)
      local _, err = fake:record("session.move_block", a)
      if err then
        return nil, err
      end
      assert(a.block_id ~= a.anchor_block_id, "move_block: block and anchor are the same")
      assert(fake:take(a.block_id), "move_block: no pane " .. tostring(a.block_id))
      local placed = fake:place(a.anchor_block_id, leaf(a.block_id), a.direction, a.side, a.ratio)
      assert(placed, "move_block: anchor not in a window: " .. tostring(a.anchor_block_id))
      return {}
    end,
    new_split = function(a)
      local _, err = fake:record("session.new_split", a)
      if err then
        return nil, err
      end
      fake.next_id = fake.next_id + 1
      local id = "block:new" .. fake.next_id
      fake.labels[id] = a.layout.label
      assert(
        fake:place(a.anchor_id, leaf(id), a.direction, a.side, a.ratio),
        "new_split: no anchor"
      )
      return { block_ids = { id } }
    end,
    swap_blocks = function(a)
      local _, err = fake:record("session.swap_blocks", a)
      if err then
        return nil, err
      end
      assert(a.block_id ~= a.other_block_id, "swap_blocks: block and other are the same")
      for _, id in ipairs({ a.block_id, a.other_block_id }) do
        local found = false
        for _, layer in ipairs(fake.layers) do
          found = found or contains(layer.layout, id)
        end
        assert(found, "swap_blocks: no pane " .. tostring(id))
      end
      for _, layer in ipairs(fake.layers) do
        swap(layer.layout, a.block_id, a.other_block_id)
      end
      return {}
    end,
    resize_pane = function(a)
      local _, err = fake:record("session.resize_pane", a)
      if err then
        return nil, err
      end
      assert(a.ratio > 0 and a.ratio < 1, "resize_pane: ratio out of range")
      for _, layer in ipairs(fake.layers) do
        local split = border(layer.layout, a.direction, a.before_block_id, a.after_block_id)
        if split then
          split.ratio = a.ratio
          return {}
        end
      end
      error("resize_pane: no such border")
    end,
    float_block = function(a)
      local _, err = fake:record("session.float_block", a)
      if err then
        return nil, err
      end
      assert(contains(fake.layers[1].layout, a.block_id), "float_block: pane is not tiled")
      fake:take(a.block_id)
      fake.layers[#fake.layers + 1] =
        { kind = "floating", layout = leaf(a.block_id), bounds = a.bounds }
      return {}
    end,
    focus_block = function(a)
      local _, err = fake:record("session.focus_block", a)
      if err then
        return nil, err
      end
      fake.focused = a.block_id
      return {}
    end,
  }
  rex = {
    session = session,
    call = function(method, a)
      local _, err = fake:record(method, a)
      if err then
        return nil, err
      end
      assert(method == "block.close", "unexpected rex.call " .. method)
      fake:take(a.block_id)
      fake.labels[a.block_id] = nil
      return {}
    end,
    block = {
      call = function(creator, method, a)
        fake:record(creator .. "." .. method, a)
        return { title = fake.titles[a.block_id] or "" }
      end,
    },
    layout = {
      block = function(spec)
        return spec
      end,
    },
    action = function(spec)
      fake.actions[spec.name] = spec
    end,
  }
  return self
end

---Runs a registered action the way a key press would.
function Fake:run(name, block_id)
  local action = assert(self.actions[name], "no action " .. name)
  return action.run({ session_id = "session:1", block_id = block_id or self.focused })
end

return Fake
