---@module "luassert"

describe("picker layout", function()
  local picker, laststatus

  after_each(function()
    if picker then
      picker:close()
    end
    vim.o.laststatus = laststatus
  end)

  it("fills a resized sidebar with items when the UI attaches", function()
    laststatus = vim.o.laststatus
    vim.o.laststatus = 3
    local items = {}
    for i = 1, vim.o.lines do
      items[i] = { text = tostring(i) }
    end
    picker = Snacks.picker.pick({
      items = items,
      format = "text",
      focus = "list",
      layout = { preset = "sidebar", preview = false },
    })
    local list = picker.list
    assert.is_true(vim.wait(1000, function()
      return list.win:valid() and #list.visible > 0
    end))
    local initial = vim.api.nvim_win_get_height(list.win.win)

    vim.o.laststatus = 0
    vim.api.nvim_exec_autocmds("UIEnter", { group = picker.layout.root.augroup })
    vim.api.nvim_exec_autocmds("UIEnter", { group = list.win.augroup })
    local height = vim.api.nvim_win_get_height(list.win.win)
    assert.are.equal(initial + 1, height)
    assert.are.equal(height, #list.visible)
  end)
end)
