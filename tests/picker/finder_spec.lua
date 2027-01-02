---@module 'luassert'

require("snacks")
local Async = require("snacks.picker.util.async")
local Filter = require("snacks.picker.core.filter")
local Finder = require("snacks.picker.core.finder")

describe("picker.finder", function()
  after_each(function()
    Async.abort()
    for _ = 1, 5 do
      Async.step()
    end
  end)

  it("does not duplicate items when restarted before the previous task runs", function()
    local picker = {
      opts = { limit = 100 },
      closed = false,
      matcher = { task = Async.nop() },
      update = function() end,
    }
    local finder = Finder.new(function()
      return function(cb)
        for _, text in ipairs({ "a", "b", "c" }) do
          cb({ text = text })
        end
      end
    end)
    finder:init(Filter.new(picker))
    finder:run(picker)
    finder:run(picker)

    for _ = 1, 10 do
      Async.step()
    end

    assert.equals(3, #finder.items)
  end)
end)
