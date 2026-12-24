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

  it("does not error when closed while an async finder task is suspended", function()
    local updated = false
    local picker = {
      opts = {},
      closed = false,
      matcher = { task = Async.nop() },
      update = function()
        updated = true
      end,
    }

    local f = Finder.new(function(_, ctx)
      return function(cb)
        ctx.async:suspend()
        cb({ text = "item" })
      end
    end)
    f:init(Filter.new(picker))
    f:run(picker)

    -- Step once so the finder coroutine suspends
    Async.step()

    -- Simulate Picker:close() running scheduled cleanup before the aborted task steps
    f:abort()
    picker.closed = true
    f:close()
    picker.matcher = nil

    assert.has_no.errors(function()
      Async.step()
      Async.step()
    end)
    assert.is_false(updated)
  end)

  it("ignores done callback from a superseded aborted finder task", function()
    local updates = 0
    local resumes = 0
    local picker = {
      opts = {},
      closed = false,
      matcher = {
        task = {
          resume = function()
            resumes = resumes + 1
          end,
        },
      },
      update = function()
        updates = updates + 1
      end,
    }

    local f = Finder.new(function(_, ctx)
      return function(cb)
        ctx.async:suspend()
        cb({ text = "item" })
      end
    end)
    f:init(Filter.new(picker))
    f:run(picker)
    Async.step()

    -- Restart finder while the first task is still suspended
    f:run(picker)
    Async.step()
    Async.step()

    assert.are.equal(0, updates)
    assert.are.equal(0, resumes)

    f:close()
  end)
end)
