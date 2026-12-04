local fresh = require("helpers.load")
local Fake = require("helpers.fake_rex")

describe("zen", function()
  local layouts, zen

  before_each(function()
    layouts = fresh()
    zen = require("rex-layouts.zen")
  end)

  local stack = { "v", 0.25, "p1", { "v", 1 / 3, "p2", { "v", 0.5, "p3", "p4" } } }

  local function setup(tiled, opts)
    local fake = Fake.new(tiled):install()
    layouts.setup(opts)
    return fake
  end

  local unpack = table.unpack or unpack

  local function split_args(fake)
    for _, c in ipairs(fake.calls) do
      if c.method == "session.new_split" then
        return c.args
      end
    end
  end

  local function placeholder(fake)
    for id, label in pairs(fake.labels) do
      if label:sub(1, #zen.PREFIX) == zen.PREFIX then
        return id, label
      end
    end
  end

  it("floats the pane and leaves a placeholder in its spot", function()
    local fake = setup(stack)
    assert.same({ zen = true, block_id = "p2" }, fake:run("layout_zen", "p2"))
    local id, label = placeholder(fake)
    assert.equal(zen.PREFIX .. require("rex-layouts.tree").short_id("p2"), label)
    assert.same({ "v", 0.25, "p1", { "v", 1 / 3, id, { "v", 0.5, "p3", "p4" } } }, fake:tiled())
    assert.same({ "p2" }, fake:floating())
    assert.same({ 0.05, 0.03, 0.9, 0.94 }, fake.layers[2].bounds)
    assert.equal("p2", fake.focused)
  end)

  it("puts the pane back exactly where it was", function()
    local fake = setup(stack)
    fake:run("layout_zen", "p2")
    assert.same({ zen = false, block_id = "p2" }, fake:run("layout_zen", "p2"))
    assert.same(stack, fake:tiled())
    assert.same({}, fake:floating())
    assert.is_nil(placeholder(fake))
  end)

  it("puts the pane back when run on the placeholder", function()
    local fake = setup(stack)
    fake:run("layout_zen", "p3")
    local id = placeholder(fake)
    fake:run("layout_zen", id)
    assert.same(stack, fake:tiled())
    assert.equal("p3", fake.focused)
  end)

  it("works for the only pane in a tab", function()
    local fake = setup("p1")
    fake:run("layout_zen", "p1")
    local id = placeholder(fake)
    assert.equal(id, fake:tiled())
    fake:run("layout_zen", "p1")
    assert.equal("p1", fake:tiled())
  end)

  it("puts the pane at the end when its placeholder was closed", function()
    local fake = setup(stack)
    fake:run("layout_zen", "p2")
    rex.call("block.close", { block_id = placeholder(fake) })
    fake:run("layout_zen", "p2")
    local tree = require("rex-layouts.tree")
    assert.same({ "p1", "p3", "p4", "p2" }, tree.panes(tree.from_view(fake.layers[1].layout)))
  end)

  it("explains when no tiled pane is left to return to", function()
    local fake = setup("p1")
    fake:run("layout_zen", "p1")
    rex.call("block.close", { block_id = placeholder(fake) })
    assert.has_error(function()
      fake:run("layout_zen", "p1")
    end, "rex-layouts: the tab has no tiled pane to put the zen pane next to")
  end)

  it("does nothing on a placeholder whose pane is gone", function()
    local fake = setup(stack)
    fake:run("layout_zen", "p2")
    local id = placeholder(fake)
    fake:take("p2")
    assert.is_nil(fake:run("layout_zen", id))
  end)

  it("does nothing without a pane or a tab", function()
    local fake = setup(stack)
    assert.is_nil(fake.actions.layout_zen.run({ session_id = "s" }))
    fake.layers = {}
    assert.is_nil(fake:run("layout_zen", "p1"))
  end)

  it("passes the title, colors, and zen pane to the placeholder", function()
    local fake = setup(stack, { zen = { hint = "press alt+f", colors = { title = "#ff0000" } } })
    fake.titles.p2 = "htop ~"
    fake:run("layout_zen", "p2")
    local split = split_args(fake)
    local cmd = split.layout.options.command
    assert.same(
      { "/bin/sh", "-c", zen.SCRIPT, "zen", "htop ~", "press alt+f", "p2" },
      { unpack(cmd, 1, 7) }
    )
    assert.same({ "38;2;255;0;0", "38;2;248;248;242", "38;2;98;114;164" }, { unpack(cmd, 8, 10) })
    assert.is_false(split.layout.options.login)
  end)

  it("calls an untitled pane 'a pane'", function()
    local fake = setup(stack)
    fake:run("layout_zen", "p2")
    assert.equal("a pane", split_args(fake).layout.options.command[5])
  end)

  it("raises Rex errors", function()
    local fake = setup(stack)
    fake.fail["session.float_block"] = "bad_request"
    assert.has_error(function()
      fake:run("layout_zen", "p2")
    end, "rex-layouts: session.float_block: bad_request")
  end)

  it("works on a recorded Rex view of a zen pane", function()
    local fake = Fake.from_view(require("fixtures.main_vertical_zen")):install()
    layouts.setup()
    local floating = "block:00000000-0000-0000-0000-000000000001"
    local before = Fake.compact(fake.layers[1].layout)
    fake:run("layout_zen", floating)
    local after = fake:tiled()
    -- The pane took the placeholder's spot; nothing else moved.
    assert.equal(before[2], after[2])
    assert.same(before[3], after[3])
    assert.equal(floating, after[4][3])
    assert.same({}, fake:floating())
  end)

  describe("sgr", function()
    it("converts hex colors", function()
      assert.equal("38;2;189;147;249", zen.sgr("#bd93f9"))
      assert.equal("38;2;189;147;249", zen.sgr("bd93f9"))
    end)

    it("falls back to the default color", function()
      assert.equal("39", zen.sgr("purple"))
    end)
  end)
end)
