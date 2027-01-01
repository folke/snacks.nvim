---@module "luassert"

local image = require("snacks.image.image")
local terminal = Snacks.image.terminal

describe("image.del", function()
  local orig_request = terminal.request

  local function capture(fn)
    local calls = {}
    terminal.request = function(opts)
      table.insert(calls, opts)
    end
    fn()
    terminal.request = orig_request
    return calls
  end

  local function new_image(placements)
    return setmetatable({ id = 42, placements = placements }, { __index = image })
  end

  it("deletes the requested placement id", function()
    local img = new_image({ [2] = {}, [5] = {} })
    local calls = capture(function()
      img:del(5)
    end)
    assert.are.same({ { a = "d", d = "i", i = 42, p = 5 } }, calls)
    assert.are.same({ [2] = {} }, img.placements)
  end)

  it("deletes every placement id", function()
    local img = new_image({ [2] = {}, [5] = {} })
    local calls = capture(function()
      img:del()
    end)
    local pids = {}
    local final = false
    for _, call in ipairs(calls) do
      if call.p then
        pids[call.p] = true
      else
        assert.are.same({ a = "d", d = "i", i = 42 }, call)
        final = true
      end
    end
    assert.are.same({ [2] = true, [5] = true }, pids)
    assert.is_true(final)
  end)
end)
