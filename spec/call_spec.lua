local fresh = require("helpers.load")
local Fake = require("helpers.fake_rex")

describe("call", function()
  local call

  before_each(function()
    fresh()
    call = require("rex-layouts.call")
  end)

  it("sends session methods through rex.session", function()
    local fake = Fake.new("p1"):install()
    call("session.focus_block", { block_id = "p1" })
    assert.equal("session.focus_block", fake.calls[1].method)
  end)

  it("sends other methods through rex.call", function()
    local fake = Fake.new({ "h", 0.5, "p1", "p2" }):install()
    call("block.close", { block_id = "p2" })
    assert.equal("p1", fake:tiled())
  end)

  it("raises the error Rex returns", function()
    local fake = Fake.new("p1"):install()
    fake.fail["block.close"] = "not_found"
    assert.has_error(function()
      call("block.close", { block_id = "p9" })
    end, "rex-layouts: block.close: not_found")
  end)
end)
