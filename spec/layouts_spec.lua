local fresh = require("helpers.load")

describe("built-in layouts", function()
  local layouts, tree
  local opts = { main_ratio = 0.6 }

  before_each(function()
    fresh()
    layouts = require("rex-layouts.layouts")
    tree = require("rex-layouts.tree")
  end)

  local function ids(n)
    local t = {}
    for i = 1, n do
      t[i] = "p" .. i
    end
    return t
  end

  local function show(t)
    if type(t) == "string" then
      return t
    end
    return ("%s%.2f(%s,%s)"):format(t.direction:sub(1, 1), t.ratio, show(t.before), show(t.after))
  end

  it("keeps every pane, in order", function()
    for name, layout in pairs(layouts) do
      for n = 2, 9 do
        local got = tree.panes(layout.build(ids(n), opts))
        assert.same(ids(n), got, name .. " n=" .. n)
      end
    end
  end)

  it("has a title for each", function()
    for name, layout in pairs(layouts) do
      assert.is_string(layout.title, name)
    end
  end)

  local shapes = {
    main_vertical = {
      [2] = "h0.60(p1,p2)",
      [4] = "h0.60(p1,v0.33(p2,v0.50(p3,p4)))",
    },
    main_horizontal = {
      [2] = "v0.60(p1,p2)",
      [4] = "v0.60(p1,h0.33(p2,h0.50(p3,p4)))",
    },
    dwindle = {
      [2] = "h0.50(p1,p2)",
      [4] = "h0.50(p1,v0.50(p2,h0.50(p3,p4)))",
    },
    grid = {
      [2] = "h0.50(p1,p2)",
      [3] = "v0.50(h0.50(p1,p2),p3)",
      [4] = "v0.50(h0.50(p1,p2),h0.50(p3,p4))",
      [5] = "v0.50(h0.33(p1,h0.50(p2,p3)),h0.50(p4,p5))",
      [7] = "v0.33(h0.33(p1,h0.50(p2,p3)),v0.50(h0.50(p4,p5),h0.50(p6,p7)))",
    },
    three_column = {
      [2] = "h0.50(p1,p2)",
      [3] = "h0.50(p1,h0.50(p2,p3))",
      [4] = "h0.50(p1,h0.50(v0.50(p2,p3),p4))",
      [6] = "h0.50(p1,h0.50(v0.33(p2,v0.50(p3,p4)),v0.50(p5,p6)))",
    },
    even_horizontal = {
      [2] = "h0.50(p1,p2)",
      [4] = "h0.25(p1,h0.33(p2,h0.50(p3,p4)))",
    },
    even_vertical = {
      [2] = "v0.50(p1,p2)",
      [4] = "v0.25(p1,v0.33(p2,v0.50(p3,p4)))",
    },
  }

  for name, by_count in pairs(shapes) do
    for n, want in pairs(by_count) do
      it(("builds %s for %d panes"):format(name, n), function()
        assert.equal(want, show(layouts[name].build(ids(n), opts)))
      end)
    end
  end

  it("covers every built-in layout above", function()
    for name in pairs(layouts) do
      assert.is_table(shapes[name], name)
    end
  end)

  it("uses main_ratio", function()
    local t = layouts.main_vertical.build(ids(3), { main_ratio = 0.7 })
    assert.equal(0.7, t.ratio)
  end)

  it("runs the README's two_up example", function()
    local layouts_api = fresh()
    local two_up = function(list)
      if #list == 2 then
        return layouts_api.even(list, "horizontal")
      end
      return layouts_api.split(
        "vertical",
        0.7,
        layouts_api.split("horizontal", 0.5, list[1], list[2]),
        layouts_api.even(list, "horizontal", 3)
      )
    end
    assert.equal("h0.50(p1,p2)", show(two_up(ids(2))))
    assert.equal("v0.70(h0.50(p1,p2),h0.50(p3,p4))", show(two_up(ids(4))))
    assert.same(ids(5), tree.panes(two_up(ids(5))))
  end)
end)
