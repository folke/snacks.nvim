---@module 'luassert'

local Async = require("snacks.picker.util.async")
local Lsp = require("snacks.picker.source.lsp")

describe("picker.lsp", function()
  it("requests call hierarchy from wrapped clients", function()
    local uri = "file:///tmp/calls.go"
    local range = {
      start = { line = 0, character = 0 },
      ["end"] = { line = 0, character = 6 },
    }
    local symbol = {
      name = "helper",
      kind = 12,
      uri = uri,
      range = range,
      selectionRange = range,
    }
    local caller = {
      name = "main",
      kind = 12,
      uri = uri,
      range = range,
      selectionRange = range,
    }
    local client = {
      id = 1,
      name = "fake",
      offset_encoding = "utf-8",
      wrapped = true,
      supports_method = function()
        return true
      end,
      request = function(_, method, _, cb)
        if method == "textDocument/prepareCallHierarchy" then
          cb(nil, { symbol }, { params = {} })
        elseif method == "callHierarchy/incomingCalls" then
          cb(nil, { { from = caller, fromRanges = { range } } }, { params = {} })
        end
        return true, 1
      end,
    }

    local get_clients = vim.lsp.get_clients
    local make_position_params = vim.lsp.util.make_position_params
    vim.lsp.get_clients = function()
      return { client }
    end
    vim.lsp.util.make_position_params = function()
      return { textDocument = { uri = uri }, position = { line = 0, character = 0 } }
    end

    local items = {}
    local task = Async.new(function()
      local finder = Lsp.call_hierarchy({}, { current_buf = 0, current_win = 0 }, true)
      finder(function(item)
        table.insert(items, item)
      end)
    end)
    task:step()

    local done = vim.wait(1000, function()
      return #items > 0
    end)

    vim.lsp.get_clients = get_clients
    vim.lsp.util.make_position_params = make_position_params

    assert.is_true(done)
    assert.are.equal("main", items[1].name)
  end)
end)
