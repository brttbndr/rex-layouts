local fresh = require("helpers.load")
local Fake = require("helpers.fake_rex")

describe("tree", function()
  local tree

  before_each(function()
    fresh()
    tree = require("rex-layouts.tree")
  end)

  local function ids(n)
    local t = {}
    for i = 1, n do
      t[i] = "p" .. i
    end
    return t
  end

  local function shares(t, size, out)
    out = out or {}
    if type(t) == "string" then
      out[t] = size
      return out
    end
    shares(t.before, size * t.ratio, out)
    shares(t.after, size * (1 - t.ratio), out)
    return out
  end

  describe("even", function()
    it("gives every pane the same share", function()
      for n = 1, 8 do
        for id, share in pairs(shares(tree.even(ids(n), "vertical"), 1)) do
          assert.is_true(math.abs(share - 1 / n) < 1e-9, ("n=%d %s=%f"):format(n, id, share))
        end
      end
    end)

    it("lays out a range of the list", function()
      assert.same(tree.split("horizontal", 0.5, "p2", "p3"), tree.even(ids(3), "horizontal", 2))
      assert.equal("p3", tree.even(ids(3), "horizontal", 3, 3))
    end)
  end)

  describe("panes", function()
    it("lists panes left to right, top to bottom", function()
      local t = tree.split("horizontal", 0.5, "a", tree.split("vertical", 0.5, "b", "c"))
      assert.same({ "a", "b", "c" }, tree.panes(t))
    end)

    it("lists nothing for an empty tab", function()
      assert.same({}, tree.panes(nil))
    end)
  end)

  describe("same_shape", function()
    local a = tree.split("horizontal", 0.5, "a", "b")

    it("ignores which pane is where", function()
      assert.is_true(tree.same_shape(a, tree.split("horizontal", 0.5, "x", "y")))
    end)

    it("allows ratios Rex rounded", function()
      assert.is_true(tree.same_shape(a, tree.split("horizontal", 0.51, "a", "b")))
      assert.is_false(tree.same_shape(a, tree.split("horizontal", 0.6, "a", "b")))
    end)

    it("compares direction and nesting", function()
      assert.is_false(tree.same_shape(a, tree.split("vertical", 0.5, "a", "b")))
      assert.is_false(tree.same_shape(a, tree.split("horizontal", 0.5, "a", a)))
      assert.is_false(tree.same_shape(a, "a"))
      assert.is_true(tree.same_shape("a", "b"))
      assert.is_true(tree.same_shape(nil, nil))
      assert.is_false(tree.same_shape(nil, "a"))
    end)
  end)

  describe("plan", function()
    -- A random tree in the fake's compact form over the given panes, in order.
    local function random_tree(list, i, j)
      i, j = i or 1, j or #list
      if i == j then
        return list[i]
      end
      local cut = math.random(i, j - 1)
      return {
        math.random() < 0.5 and "h" or "v",
        math.random(1, 9) / 10,
        random_tree(list, i, cut),
        random_tree(list, cut + 1, j),
      }
    end

    local function permute(list)
      local out = { (table.unpack or unpack)(list) }
      for i = #out, 2, -1 do
        local j = math.random(i)
        out[i], out[j] = out[j], out[i]
      end
      return out
    end

    it("turns any tree into any target with move_block", function()
      math.randomseed(7)
      for n = 1, 8 do
        for _ = 1, 40 do
          local fake = Fake.new(random_tree(ids(n))):install()
          -- The target may order panes differently from the tab.
          local target = tree.from_view(Fake.node(random_tree(permute(ids(n)))))
          for _, move in ipairs(tree.plan(target)) do
            move.side = "after"
            rex.session.move_block(move)
          end
          assert.same(target, tree.from_view(fake.layers[1].layout))
        end
      end
    end)

    it("makes one move per split", function()
      assert.equal(3, #tree.plan(tree.even(ids(4), "vertical")))
      assert.same({}, tree.plan("p1"))
    end)
  end)

  describe("from_view", function()
    it("reads a recorded Rex view", function()
      local view = require("fixtures.nested_4")
      local t = tree.from_view(view.windows[1].layers[1].layout)
      assert.equal(4, #tree.panes(t))
      assert.equal("vertical", t.direction)
      assert.equal(0.5, t.ratio)
    end)

    it("returns nil for an empty layer", function()
      assert.is_nil(tree.from_view(nil))
    end)
  end)

  describe("find_layer", function()
    local view = require("fixtures.main_vertical_zen")
    local floating = "block:00000000-0000-0000-0000-000000000001"

    it("finds a floating pane's layer", function()
      local layers, layer = tree.find_layer(view, floating)
      assert.equal(2, #layers)
      assert.equal("floating", layer.kind)
    end)

    it("finds a tiled pane's layer", function()
      local _, layer = tree.find_layer(view, "block:00000000-0000-0000-0000-000000000002")
      assert.equal("tiled", layer.kind)
    end)

    it("falls back to the active tab", function()
      local _, layer = tree.find_layer(view, "block:missing")
      assert.equal("tiled", layer.kind)
    end)

    it("returns nothing without an active tab", function()
      assert.is_nil(tree.find_layer({ windows = {} }, "x"))
      assert.is_nil(tree.find_layer({}, "x"))
    end)
  end)

  describe("same_places", function()
    it("compares splits and panes, not ratios", function()
      local a = tree.split("horizontal", 0.5, "a", tree.split("vertical", 0.5, "b", "c"))
      local b = tree.split("horizontal", 0.7, "a", tree.split("vertical", 0.2, "b", "c"))
      assert.is_true(tree.same_places(a, b))
      assert.is_false(tree.same_places(a, tree.split("horizontal", 0.5, "a", "b")))
      assert.is_false(tree.same_places(a, tree.split("vertical", 0.5, "a", a.after)))
      assert.is_false(
        tree.same_places(
          a,
          tree.split("horizontal", 0.5, "a", tree.split("vertical", 0.5, "c", "b"))
        )
      )
    end)
  end)

  describe("resizes", function()
    it("resizes only the splits whose ratios differ", function()
      local current = tree.split("horizontal", 0.5, "a", tree.split("vertical", 0.5, "b", "c"))
      local target = tree.split("horizontal", 0.51, "a", tree.split("vertical", 0.25, "b", "c"))
      assert.same({
        { direction = "vertical", before_block_id = "b", after_block_id = "c", ratio = 0.25 },
      }, tree.resizes(current, target))
    end)

    it("names each split by the first pane on each side", function()
      local current = tree.split("vertical", 0.5, tree.split("horizontal", 0.5, "a", "b"), "c")
      local target = tree.split("vertical", 0.7, current.before, "c")
      assert.same({
        { direction = "vertical", before_block_id = "a", after_block_id = "c", ratio = 0.7 },
      }, tree.resizes(current, target))
    end)
  end)

  describe("balance", function()
    it("gives every pane the same area", function()
      local lopsided = tree.split(
        "horizontal",
        0.8,
        "p1",
        tree.split("vertical", 0.1, tree.split("horizontal", 0.9, "p2", "p3"), "p4")
      )
      local balanced = tree.balance(lopsided)
      assert.is_true(tree.same_places(lopsided, balanced))
      for id, share in pairs(shares(balanced, 1)) do
        assert.is_true(math.abs(share - 0.25) < 1e-9, id)
      end
    end)

    it("leaves a single pane alone", function()
      assert.equal("p1", tree.balance("p1"))
    end)
  end)

  describe("rotation", function()
    -- Plays the swaps on a list of places and returns who ends up where.
    local function play(list, step)
      local places = {}
      for i, id in ipairs(list) do
        places[i] = id
      end
      for _, pair in ipairs(tree.rotation(list, step)) do
        local i, j = tree.index(places, pair[1]), tree.index(places, pair[2])
        places[i], places[j] = places[j], places[i]
      end
      return places
    end

    it("moves every pane one place forward", function()
      assert.same({ "p4", "p1", "p2", "p3" }, play(ids(4), 1))
      assert.same({ "p2", "p1" }, play(ids(2), 1))
    end)

    it("moves every pane one place back", function()
      assert.same({ "p2", "p3", "p4", "p1" }, play(ids(4), -1))
    end)

    it("makes n - 1 swaps, and none for one pane", function()
      assert.equal(3, #tree.rotation(ids(4), 1))
      assert.same({}, tree.rotation(ids(1), 1))
      assert.same({}, tree.rotation(ids(1), -1))
    end)
  end)

  it("finds a pane's index", function()
    assert.equal(2, tree.index(ids(3), "p2"))
    assert.is_nil(tree.index(ids(3), "p9"))
    assert.is_nil(tree.index(ids(3), nil))
  end)

  it("shortens IDs the way Rex does", function()
    assert.equal("1da5a2", tree.short_id("block:01a23e99-e705-7213-82d0-4093551da5a2"))
  end)
end)
