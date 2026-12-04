local fresh = require("helpers.load")
local Fake = require("helpers.fake_rex")

describe("rex-layouts", function()
  local layouts

  before_each(function()
    layouts = fresh()
  end)

  local four = { "v", 0.5, "p1", { "h", 0.5, "p2", { "v", 0.5, "p3", "p4" } } }

  describe("setup", function()
    it("defines an action for each layout, the cycle, and zen", function()
      local fake = Fake.new("p1"):install()
      layouts.setup()
      for name in pairs(layouts.layouts) do
        assert.is_table(fake.actions["layout_" .. name], name)
      end
      assert.equal("Layout: Main Vertical", fake.actions.layout_main_vertical.title)
      assert.is_table(fake.actions.layout_cycle)
      assert.is_table(fake.actions.layout_zen)
    end)

    it("merges options over the defaults", function()
      Fake.new("p1"):install()
      layouts.setup({ main_ratio = 0.7, zen = { colors = { hint = "#000000" } } })
      assert.equal(0.7, layouts.options.main_ratio)
      assert.equal("#000000", layouts.options.zen.colors.hint)
      assert.equal("#bd93f9", layouts.options.zen.colors.title)
      assert.same({ "main_vertical", "dwindle", "even_horizontal" }, layouts.options.cycle)
    end)

    it("replaces lists instead of merging them", function()
      Fake.new("p1"):install()
      layouts.setup({ cycle = { "even_vertical" }, zen = { bounds = { 0, 0, 1, 1 } } })
      assert.same({ "even_vertical" }, layouts.options.cycle)
      assert.same({ 0, 0, 1, 1 }, layouts.options.zen.bounds)
    end)

    local bad = {
      { { colour = 1 }, "unknown option colour" },
      { { zen = { bound = {} } }, "unknown option zen.bound" },
      { { main_ratio = "big" }, "option main_ratio must be a number" },
      { { cycle = {} }, "cycle must list at least one layout" },
      { { cycle = { "grid" } }, "cycle names unknown layout grid" },
      { { main_ratio = 1 }, "main_ratio must be between 0 and 1" },
      { { zen = { bounds = { 0, 0, 1 } } }, "zen.bounds must be { x, y, w, h }" },
      {
        { zen = { bounds = { 0, 0, 1, "1" } } },
        "zen.bounds values must be fractions between 0 and 1",
      },
      {
        { zen = { bounds = { 0, 0, 1, 2 } } },
        "zen.bounds values must be fractions between 0 and 1",
      },
      { { zen = { bounds = { 0.5, 0, 0.6, 1 } } }, "zen.bounds must fit inside the tab" },
    }
    for _, case in ipairs(bad) do
      it("rejects " .. case[2], function()
        Fake.new("p1"):install()
        assert.has_error(function()
          layouts.setup(case[1])
        end, "rex-layouts: " .. case[2])
      end)
    end

    it("registers layouts passed to it", function()
      local fake = Fake.new("p1"):install()
      layouts.setup({
        layouts = {
          columns = {
            title = "Columns",
            build = function(ids)
              return layouts.even(ids, "horizontal")
            end,
          },
        },
        cycle = { "columns" },
      })
      assert.equal("Layout: Columns", fake.actions.layout_columns.title)
    end)
  end)

  describe("register", function()
    it("defines the action when setup has run", function()
      local fake = Fake.new("p1"):install()
      layouts.setup()
      layouts.register("rows", {
        build = function(ids)
          return layouts.even(ids, "vertical")
        end,
      })
      assert.equal("Layout: rows", fake.actions.layout_rows.title)
    end)

    it("waits for setup otherwise", function()
      local fake = Fake.new("p1"):install()
      layouts.register("rows", {
        build = function(ids)
          return layouts.even(ids, "vertical")
        end,
      })
      assert.is_nil(fake.actions.layout_rows)
      layouts.setup()
      assert.is_table(fake.actions.layout_rows)
    end)

    it("rejects bad names and layouts", function()
      assert.has_error(function()
        layouts.register("Bad-Name", { build = print })
      end, "rex-layouts: layout names use lowercase letters, digits, and underscores")
      assert.has_error(function()
        layouts.register("nobuild", {})
      end, "rex-layouts: layout nobuild needs a build function")
      assert.has_error(function()
        layouts.register("notable", "x")
      end)
    end)
  end)

  describe("layout actions", function()
    it("rearrange the tab and keep pane order", function()
      local fake = Fake.new(four):install()
      layouts.setup()
      assert.same({ layout = "main_vertical", panes = 4 }, fake:run("layout_main_vertical", "p1"))
      assert.same({ "h", 0.6, "p1", { "v", 1 / 3, "p2", { "v", 0.5, "p3", "p4" } } }, fake:tiled())
    end)

    it("make no moves when the tab already has the layout", function()
      local fake = Fake.new(four):install()
      layouts.setup()
      fake:run("layout_dwindle", "p1")
      local moves = fake:count("session.move_block")
      fake:run("layout_dwindle", "p1")
      assert.equal(moves, fake:count("session.move_block"))
    end)

    it("leave a single pane alone", function()
      local fake = Fake.new("p1"):install()
      layouts.setup()
      assert.same({ layout = "even_vertical", panes = 1 }, fake:run("layout_even_vertical", "p1"))
      assert.equal(0, fake:count("session.move_block"))
    end)

    it("handle a tab with no tiled panes", function()
      local fake = Fake.new(nil):install()
      layouts.setup()
      assert.same({ layout = "dwindle", panes = 0 }, fake:run("layout_dwindle", "p1"))
    end)

    it("use the active tab when the pane is unknown", function()
      local fake = Fake.new(four):install()
      layouts.setup()
      fake:run("layout_even_horizontal", "block:gone")
      assert.equal("h", fake:tiled()[1])
    end)

    it("raise Rex errors", function()
      local fake = Fake.new(four):install()
      layouts.setup()
      fake.fail["session.move_block"] = "conflict"
      assert.has_error(function()
        fake:run("layout_main_vertical", "p1")
      end, "rex-layouts: session.move_block: conflict")
    end)
  end)

  describe("layout_cycle", function()
    it("steps through the cycle in order", function()
      local fake = Fake.new(four):install()
      layouts.setup()
      local seen = {}
      for _ = 1, 4 do
        seen[#seen + 1] = fake:run("layout_cycle", "p1").layout
      end
      assert.same({ "main_vertical", "dwindle", "even_horizontal", "main_vertical" }, seen)
    end)

    it("never repeats a shape, even when layouts coincide", function()
      local tree = require("rex-layouts.tree")
      for n = 2, 6 do
        local ids = {}
        for i = 1, n do
          ids[i] = "p" .. i
        end
        local fake = Fake.new("p1"):install()
        fake.layers[1].layout = Fake.from_tree(tree.even(ids, "vertical"))
        layouts.setup({ cycle = { "main_vertical", "dwindle", "even_horizontal", "even_vertical" } })
        for step = 1, 8 do
          local before = tree.from_view(fake.layers[1].layout)
          fake:run("layout_cycle", "p1")
          local after = tree.from_view(fake.layers[1].layout)
          assert.is_false(tree.same_shape(before, after), ("n=%d step %d"):format(n, step))
        end
        layouts = fresh()
      end
    end)
  end)

  describe("next_layout", function()
    local tree

    before_each(function()
      tree = require("rex-layouts.tree")
    end)

    it("starts the cycle for an unknown shape", function()
      local t = tree.split("vertical", 0.3, "a", tree.split("horizontal", 0.8, "b", "c"))
      assert.equal("main_vertical", layouts.next_layout(t, { "main_vertical", "dwindle" }))
    end)

    it("returns the first entry for one pane or none", function()
      assert.equal("dwindle", layouts.next_layout("a", { "dwindle" }))
      assert.equal("dwindle", layouts.next_layout(nil, { "dwindle" }))
    end)

    it("returns the first entry when every entry looks the same", function()
      local t = tree.split("vertical", 0.5, "a", "b")
      assert.equal("even_vertical", layouts.next_layout(t, { "even_vertical" }))
    end)
  end)
end)
