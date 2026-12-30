---@module 'luassert'

describe("debug.run", function()
  it("preserves the order of prints from the same source line", function()
    local current = vim.api.nvim_get_current_buf()
    local buf = vim.api.nvim_create_buf(true, true)
    vim.api.nvim_buf_set_name(buf, "snacks-debug-run-test.lua")
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "for i = 1, 3 do print(i) end" })
    vim.api.nvim_set_current_buf(buf)

    require("snacks.debug").run({ buf = buf, name = "snacks-debug-run-test.lua" })

    local function output()
      local ns = vim.api.nvim_get_namespaces().snacks_debug
      local marks = vim.api.nvim_buf_get_extmarks(buf, ns, 0, -1, { details = true })
      local lines = {}
      for _, mark in ipairs(marks) do
        for _, line in ipairs(mark[4].virt_lines or {}) do
          lines[#lines + 1] = line[2][1]
        end
      end
      return lines
    end

    vim.wait(1000, function()
      return #output() == 3
    end, 1)
    local actual = output()

    vim.api.nvim_set_current_buf(current)
    vim.api.nvim_buf_delete(buf, { force = true })

    assert(table.concat(actual, "\n") == "1\n2\n3", "unexpected print order: " .. table.concat(actual, ", "))
  end)
end)
