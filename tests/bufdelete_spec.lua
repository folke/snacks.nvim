---@module 'luassert'

local bufdelete = require("snacks.bufdelete")

describe("bufdelete", function()
  after_each(function()
    vim.cmd("silent! %bwipeout!")
  end)

  it("all skips buffers wiped while deleting", function()
    local dir = vim.fn.tempname()
    vim.fn.mkdir(dir, "p")

    local scratch = vim.api.nvim_create_buf(false, true)
    local bufs = {}
    for _, name in ipairs({ "a.txt", "b.txt", "c.txt" }) do
      vim.cmd("edit " .. vim.fn.fnameescape(dir .. "/" .. name))
      table.insert(bufs, vim.api.nvim_get_current_buf())
    end
    vim.api.nvim_create_autocmd("BufDelete", {
      once = true,
      callback = function()
        pcall(vim.api.nvim_buf_delete, scratch, { force = true })
      end,
    })

    assert.has_no.errors(function()
      bufdelete.all()
    end)

    for _, b in ipairs(bufs) do
      assert.are.equal(0, vim.fn.buflisted(b))
    end
    assert.is_false(vim.api.nvim_buf_is_valid(scratch))
    vim.fn.delete(dir, "rf")
  end)
end)
