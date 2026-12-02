---@module "luassert"

describe("layout", function()
  it("fits split children to the window when the UI attaches", function()
    local laststatus = vim.o.laststatus
    vim.o.laststatus = 3
    local list = Snacks.win({ show = false })
    local layout = Snacks.layout.new({
      show = false,
      wins = { list = list },
      layout = { box = "vertical", position = "left", { win = "list" } },
    })
    layout:show()
    local initial = vim.api.nvim_win_get_height(list.win)

    vim.o.laststatus = 0
    vim.api.nvim_exec_autocmds("UIEnter", { group = layout.root.augroup })
    local root_height = vim.api.nvim_win_get_height(layout.root.win)
    local list_height = vim.api.nvim_win_get_height(list.win)

    layout:close()
    vim.o.laststatus = laststatus
    assert.are.equal(initial + 1, root_height)
    assert.are.equal(root_height, list_height)
  end)
end)
