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
      for _, helper in ipairs({
        "cycle",
        "cycle_prev",
        "zen",
        "rotate_next",
        "rotate_prev",
        "swap_next",
        "swap_prev",
        "promote",
        "focus_main",
        "main_grow",
        "main_shrink",
        "balance",
      }) do
        assert.is_table(fake.actions["layout_" .. helper], helper)
        assert.equal("Layout", fake.actions["layout_" .. helper].category)
      end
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
      { { cycle = { "spiral" } }, "cycle names unknown layout spiral" },
      { { main_ratio = 1 }, "main_ratio must be between 0 and 1" },
      { { main_step = 0.5 }, "main_step must be between 0 and 0.5" },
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
      assert.has_error(function()
        layouts.register("balance", { build = print })
      end, "rex-layouts: layout name balance is taken by the layout_balance action")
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

    it("resize instead of moving when only ratios differ", function()
      local fake = Fake.new({ "h", 0.3, "p1", { "v", 0.5, "p2", "p3" } }):install()
      layouts.setup()
      fake:run("layout_main_vertical", "p1")
      assert.equal(0, fake:count("session.move_block"))
      assert.equal(1, fake:count("session.resize_pane"))
      assert.same({ "h", 0.6, "p1", { "v", 0.5, "p2", "p3" } }, fake:tiled())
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

  describe("layout_cycle_prev", function()
    it("steps through the cycle backward", function()
      local fake = Fake.new(four):install()
      layouts.setup()
      local seen = {}
      for _ = 1, 4 do
        seen[#seen + 1] = fake:run("layout_cycle_prev", "p1").layout
      end
      assert.same({ "even_horizontal", "dwindle", "main_vertical", "even_horizontal" }, seen)
    end)
  end)

  -- Each helper keeps the tab's splits, so specs compare pane order only.
  local function order(fake)
    return require("rex-layouts.tree").panes(
      require("rex-layouts.tree").from_view(fake.layers[1].layout)
    )
  end

  describe("layout_rotate_next and layout_rotate_prev", function()
    it("move every pane one place and keep the splits", function()
      local fake = Fake.new(four):install()
      layouts.setup()
      fake.focused = "p2"
      assert.same({ panes = 4 }, fake:run("layout_rotate_next"))
      assert.same({ "p4", "p1", "p2", "p3" }, order(fake))
      assert.same({ "v", 0.5, "p4", { "h", 0.5, "p1", { "v", 0.5, "p2", "p3" } } }, fake:tiled())
      assert.equal("p2", fake.focused)
      fake:run("layout_rotate_prev")
      fake:run("layout_rotate_prev")
      assert.same({ "p2", "p3", "p4", "p1" }, order(fake))
    end)

    it("leave a single pane alone", function()
      local fake = Fake.new("p1"):install()
      layouts.setup()
      fake:run("layout_rotate_next", "p1")
      assert.equal(0, fake:count("session.swap_blocks"))
    end)
  end)

  describe("layout_swap_next and layout_swap_prev", function()
    it("swap with the neighbor and wrap around", function()
      local fake = Fake.new(four):install()
      layouts.setup()
      assert.same({ panes = 4, swapped = "p3" }, fake:run("layout_swap_next", "p2"))
      assert.same({ "p1", "p3", "p2", "p4" }, order(fake))
      fake:run("layout_swap_prev", "p1")
      assert.same({ "p4", "p3", "p2", "p1" }, order(fake))
      fake:run("layout_swap_next", "p1")
      assert.same({ "p1", "p3", "p2", "p4" }, order(fake))
    end)

    it("do nothing for a pane outside the tab, or a lone pane", function()
      local fake = Fake.new(four):install()
      layouts.setup()
      assert.same({ panes = 4 }, fake:run("layout_swap_next", "block:gone"))
      fake = Fake.new("p1"):install()
      layouts.setup()
      assert.same({ panes = 1 }, fake:run("layout_swap_next", "p1"))
      assert.equal(0, fake:count("session.swap_blocks"))
    end)
  end)

  describe("layout_promote", function()
    it("swaps the pane into the main place", function()
      local fake = Fake.new(four):install()
      layouts.setup()
      fake.focused = "p3"
      assert.same({ panes = 4, main = "p3" }, fake:run("layout_promote"))
      assert.same({ "p3", "p2", "p1", "p4" }, order(fake))
      assert.equal("p3", fake.focused)
    end)

    it("swaps the main pane with the next one and focuses it", function()
      local fake = Fake.new(four):install()
      layouts.setup()
      fake.focused = "p1"
      assert.same({ panes = 4, main = "p2" }, fake:run("layout_promote"))
      assert.same({ "p2", "p1", "p3", "p4" }, order(fake))
      assert.equal("p2", fake.focused)
    end)

    it("does nothing for a lone pane", function()
      local fake = Fake.new("p1"):install()
      layouts.setup()
      assert.same({ panes = 1 }, fake:run("layout_promote", "p1"))
    end)
  end)

  describe("layout_focus_main", function()
    it("focuses the first pane", function()
      local fake = Fake.new(four):install()
      layouts.setup()
      fake.focused = "p4"
      assert.same({ panes = 4, main = "p1" }, fake:run("layout_focus_main"))
      assert.equal("p1", fake.focused)
    end)

    it("does nothing in an empty tab", function()
      local fake = Fake.new(nil):install()
      layouts.setup()
      assert.same({ panes = 0 }, fake:run("layout_focus_main", "p1"))
      assert.equal(0, fake:count("session.focus_block"))
    end)
  end)

  describe("layout_main_grow and layout_main_shrink", function()
    it("resize the outermost split and keep the share for the layout", function()
      local fake = Fake.new(four):install()
      layouts.setup()
      fake:run("layout_main_vertical", "p1")
      local result = fake:run("layout_main_grow", "p1")
      assert.is_true(math.abs(result.ratio - 0.65) < 1e-9)
      assert.is_true(math.abs(fake:tiled()[2] - 0.65) < 1e-9)
      assert.is_true(math.abs(layouts.options.main_ratio - 0.65) < 1e-9)
      assert.equal(
        "main_vertical",
        layouts.layout_of(require("rex-layouts.tree").from_view(fake.layers[1].layout))
      )
      -- The cycle still knows where the tab is.
      assert.equal("dwindle", fake:run("layout_cycle", "p1").layout)
    end)

    it("leave main_ratio alone for a layout it doesn't shape", function()
      local fake = Fake.new(four):install()
      layouts.setup()
      fake:run("layout_dwindle", "p1")
      fake:run("layout_main_shrink", "p1")
      assert.is_true(math.abs(fake:tiled()[2] - 0.45) < 1e-9)
      assert.equal(0.6, layouts.options.main_ratio)
    end)

    it("resize a tab in no layout", function()
      local fake = Fake.new({ "h", 0.3, "p1", { "h", 0.2, "p2", "p3" } }):install()
      layouts.setup()
      fake:run("layout_main_grow", "p1")
      assert.is_true(math.abs(fake:tiled()[2] - 0.35) < 1e-9)
      assert.equal(0.6, layouts.options.main_ratio)
    end)

    it("stop at 0.1 and 0.9", function()
      local fake = Fake.new({ "h", 0.88, "p1", "p2" }):install()
      layouts.setup({ main_step = 0.2 })
      assert.equal(0.9, fake:run("layout_main_grow", "p1").ratio)
      fake = Fake.new({ "h", 0.12, "p1", "p2" }):install()
      layouts.setup({ main_step = 0.2 })
      assert.equal(0.1, fake:run("layout_main_shrink", "p1").ratio)
    end)

    it("leave a single pane alone", function()
      local fake = Fake.new("p1"):install()
      layouts.setup()
      assert.same({ panes = 1 }, fake:run("layout_main_grow", "p1"))
      assert.equal(0, fake:count("session.resize_pane"))
    end)
  end)

  describe("layout_balance", function()
    it("gives every pane the same area without moving panes", function()
      local fake = Fake.new({ "h", 0.8, "p1", { "v", 0.1, "p2", "p3" } }):install()
      layouts.setup()
      assert.same({ panes = 3 }, fake:run("layout_balance", "p1"))
      assert.equal(0, fake:count("session.move_block"))
      local tiled = fake:tiled()
      assert.is_true(math.abs(tiled[2] - 1 / 3) < 1e-9)
      assert.same({ "v", 0.5, "p2", "p3" }, tiled[4])
    end)

    it("leaves a single pane alone", function()
      local fake = Fake.new("p1"):install()
      layouts.setup()
      assert.same({ panes = 1 }, fake:run("layout_balance", "p1"))
    end)
  end)

  describe("layout_of", function()
    it("prefers the cycle, then names in order", function()
      local tree = require("rex-layouts.tree")
      layouts.setup({ cycle = { "even_horizontal" } })
      local two = tree.split("horizontal", 0.5, "a", "b")
      assert.equal("even_horizontal", layouts.layout_of(two))
      layouts.options.cycle = { "main_vertical" }
      assert.equal("dwindle", layouts.layout_of(two))
      assert.is_nil(layouts.layout_of(tree.split("horizontal", 0.3, "a", "b")))
      assert.is_nil(layouts.layout_of("a"))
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

    it("starts from the last entry when stepping back", function()
      local cycle = { "main_vertical", "dwindle" }
      assert.equal("dwindle", layouts.next_layout("a", cycle, -1))
      local t = tree.split("vertical", 0.3, "a", tree.split("horizontal", 0.8, "b", "c"))
      assert.equal("dwindle", layouts.next_layout(t, cycle, -1))
    end)

    it("returns the first entry when every entry looks the same", function()
      local t = tree.split("vertical", 0.5, "a", "b")
      assert.equal("even_vertical", layouts.next_layout(t, { "even_vertical" }))
    end)
  end)
end)
