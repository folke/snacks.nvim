---@module "luassert"

local Preview = require("snacks.picker.core.preview")

describe("picker buffer preview", function()
  local win, buf

  after_each(function()
    win:close()
    vim.api.nvim_buf_delete(buf, { force = true })
  end)

  for _, case in ipairs({
    { name = "man://snacks-preview(1)", ft = "man", reflow = false },
    { name = "snacks-preview.txt", ft = "text", reflow = true },
  }) do
    it("shows " .. case.ft .. " buffers with their expected window events", function()
      buf = vim.api.nvim_create_buf(false, true)
      vim.api.nvim_buf_set_name(buf, case.name)
      vim.bo[buf].filetype = case.ft
      vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "text", "heading" })
      vim.api.nvim_create_autocmd("BufWinEnter", {
        buffer = buf,
        callback = function()
          vim.api.nvim_buf_set_lines(buf, 0, 1, false, { "wrapped", "text" })
        end,
      })

      win = Snacks.win({ width = 20, height = 4, enter = false })
      local eventignore = vim.o.eventignore
      Preview.set_buf({ win = win }, buf)
      assert.are.equal(buf, vim.api.nvim_win_get_buf(win.win))
      assert.are.equal(eventignore, vim.o.eventignore)
      assert.are.equal("heading", vim.api.nvim_buf_get_lines(buf, case.reflow and 2 or 1, -1, false)[1])
    end)
  end
end)
