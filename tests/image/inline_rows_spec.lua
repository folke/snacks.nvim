---@module "luassert"

local terminal = require("snacks.image.terminal")
local placement = require("snacks.image.placement")
local inline = require("snacks.image.inline")

local png = vim.fn.fnamemodify("tests/image/test.png", ":p")
local events = 0

--- Places the test image as inline math in `a $x$ b`, pretending it is `width` x `height` pixels.
---@param size {width:number, height:number}
---@param line? string
local function place(size, line)
  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_set_current_buf(buf)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, { line or "a $x$ b", "last" })
  vim.api.nvim_win_set_cursor(0, { 2, 0 })
  local col = (line or "a $x$ b"):find("$", 1, true) - 1
  local doc = inline.new(buf)
  local p = placement.new(buf, png, {
    pos = { 1, col },
    range = { 1, col, 1, col + 3 },
    inline = true,
    conceal = true,
    type = "math",
  })
  doc.imgs[p.id] = p
  local function sized()
    return p._state ~= nil
  end
  vim.wait(500, sized)
  p.img.info = { format = "png", size = size, dpi = { width = 96, height = 96 } }
  p._state = nil
  p:update()
  vim.wait(500, sized)
  events = 0
  vim.wait(50)
  return buf, p
end

---@param buf number
local function marks(buf)
  return vim.api.nvim_buf_get_extmarks(buf, placement.ns, 0, -1, { details = true })
end

---@param chunks string[][]
local function cells(chunks)
  return vim.api.nvim_strwidth(chunks[1][1])
end

describe("image.inline rows", function()
  terminal._env = { name = "test", env = {}, supported = true, placeholders = true }
  terminal.size = function()
    return { cell_width = 16, cell_height = 32, scale = 1, columns = 80, rows = 24, width = 1280, height = 768 }
  end
  terminal.request = function() end
  vim.api.nvim_create_autocmd("User", {
    pattern = "SnacksImageInline",
    callback = function()
      events = events + 1
    end,
  })

  before_each(function()
    Snacks.image.config.doc.inline_rows = true
  end)

  it("gives a two level image two rows, the first inline and the second published", function()
    local buf, p = place({ width = 17, height = 57 })
    assert.same({ width = 2, height = 2 }, { width = p._state.loc.width, height = p._state.loc.height })
    local all = marks(buf)
    assert.same(1, #all)
    assert.same({ 0, 2 }, { all[1][2], all[1][3] })
    assert.same("inline", all[1][4].virt_text_pos)
    assert.same(2, cells(all[1][4].virt_text))
    assert.is_nil(all[1][4].virt_lines)
    local rows = inline.rows(buf)
    assert.same(1, #rows)
    assert.same({ 0, 2, 1 }, { rows[1].row, rows[1].col, #rows[1].lines })
    assert.same(2, cells(rows[1].lines[1]))
    assert.same(all[1][4].virt_text[1][2], rows[1].lines[1][1][2])
  end)

  it("shows a three level image in two rows", function()
    local _, p = place({ width = 127, height = 89 })
    assert.same({ width = 6, height = 2 }, { width = p._state.loc.width, height = p._state.loc.height })
  end)

  it("shows a four level image in three rows", function()
    local buf, p = place({ width = 138, height = 115 })
    assert.same({ width = 8, height = 3 }, { width = p._state.loc.width, height = p._state.loc.height })
    assert.same(2, #inline.rows(buf)[1].lines)
  end)

  it("keeps the real width of a one row image", function()
    local buf, p = place({ width = 94, height = 33 })
    assert.same({ width = 6, height = 1 }, { width = p._state.loc.width, height = p._state.loc.height })
    assert.same({}, inline.rows(buf))
  end)

  it("squeezes into one row when the option is off", function()
    Snacks.image.config.doc.inline_rows = false
    local buf, p = place({ width = 17, height = 57 })
    assert.same({ width = 3, height = 1 }, { width = p._state.loc.width, height = p._state.loc.height })
    assert.same({}, inline.rows(buf))
  end)

  it("asks the option per buffer", function()
    local asked
    Snacks.image.config.doc.inline_rows = function(buf)
      asked = buf
      return false
    end
    local buf, p = place({ width = 17, height = 57 })
    assert.same(buf, asked)
    assert.same(1, p._state.loc.height)
  end)

  it("leaves math alone on its line as it was", function()
    local buf, p = place({ width = 17, height = 57 }, "$x$")
    assert.same(2, p._state.loc.height)
    assert.same({}, inline.rows(buf))
    local below = 0
    for _, mark in ipairs(marks(buf)) do
      below = below + #(mark[4].virt_lines or {})
    end
    assert.same(1, below)
  end)

  it("publishes no rows while hidden and tells listeners", function()
    local buf, p = place({ width = 17, height = 57 })
    p:hide()
    vim.wait(500, function()
      return events > 0
    end)
    assert.same(1, events)
    assert.same({}, inline.rows(buf))
    assert.is_nil(marks(buf)[1][4].virt_text)
    p:show()
    vim.wait(500, function()
      return events > 1
    end)
    assert.same(1, #inline.rows(buf))
  end)

  it("tells listeners when an image is removed", function()
    local buf, p = place({ width = 17, height = 57 })
    p:close()
    vim.wait(500, function()
      return events > 0
    end)
    assert.same(1, events)
    assert.same({}, marks(buf))
    assert.same({}, inline.rows(buf))
  end)

  it("keeps one row on a line that wraps", function()
    vim.o.columns = 80
    vim.wo.wrap = true
    local buf, p = place({ width = 17, height = 57 }, ("word "):rep(20) .. "$x$ end")
    assert.same(1, p._state.loc.height)
    assert.same({}, inline.rows(buf))
  end)

  it("keeps the real width in one row on a line that wraps", function()
    vim.o.columns = 80
    vim.wo.wrap = true
    local _, p = place({ width = 94, height = 33 }, ("word "):rep(20) .. "$x$ end")
    assert.same({ width = 6, height = 1 }, { width = p._state.loc.width, height = p._state.loc.height })
  end)

  it("draws an image of any height in one row on a line that wraps, never below the line", function()
    vim.o.columns = 80
    vim.wo.wrap = true
    local buf, p = place({ width = 127, height = 89 }, ("word "):rep(20) .. "$x$ end")
    assert.same({ width = 3, height = 1 }, { width = p._state.loc.width, height = p._state.loc.height })
    assert.same({}, inline.rows(buf))
    assert.is_nil(marks(buf)[1][4].virt_lines)
  end)

  it("shows the one row variant on a line that wraps and the image itself where rows fit", function()
    local flat = vim.fn.fnamemodify("tests/image/math.png", ":p")
    vim.o.columns = 80
    vim.wo.wrap = true
    local buf, p = place({ width = 17, height = 57 }, ("word "):rep(20) .. "$x$ end")
    p.opts.flat = flat
    p:update()
    vim.wait(500, function()
      return p.img.src == flat
    end)
    assert.same(flat, p.img.src)
    assert.same(1, p._state.loc.height)
    assert.same(p.img.id, p._state.img)

    vim.api.nvim_buf_set_lines(buf, 0, 1, false, { "a $x$ b" })
    p:update()
    vim.wait(500, function()
      return p.img == p.main
    end)
    assert.same(png, p.img.src)
    assert.same(2, p._state.loc.height)
  end)

  it("moves an image the window edge would cut to the next screen row", function()
    vim.o.columns = 80
    vim.wo.wrap = true
    local buf, p = place({ width = 94, height = 33 }, ("x"):rep(77) .. "$x$ end")
    assert.same(3, p._state.loc.pad)
    local virt_text = marks(buf)[1][4].virt_text
    assert.same("   ", virt_text[1][1])
    assert.same(6, cells({ virt_text[2] }))
  end)

  it("keeps one row when full height would make the line wrap", function()
    vim.o.columns = 80
    vim.wo.wrap = true
    local buf, p = place({ width = 400, height = 57 }, ("x"):rep(60) .. " $x$ end")
    assert.same(1, p._state.loc.height)
    assert.same({}, inline.rows(buf))
  end)

  it("draws math broken over two lines inline, hiding both parts", function()
    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_set_current_buf(buf)
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "then $a", "=0$ does", "last" })
    vim.api.nvim_win_set_cursor(0, { 3, 0 })
    local doc = inline.new(buf)
    local p = placement.new(buf, png, {
      pos = { 1, 5 },
      range = { 1, 5, 2, 3 },
      inline = true,
      conceal = true,
      type = "math",
    })
    doc.imgs[p.id] = p
    vim.wait(500, function()
      return p._state ~= nil
    end)
    p.img.info = { format = "png", size = { width = 60, height = 33 }, dpi = { width = 96, height = 96 } }
    p._state = nil
    p:update()
    vim.wait(500, function()
      return p._state ~= nil
    end)
    local all = marks(buf)
    assert.same(1, #all)
    assert.same({ 0, 5, 1, 3 }, { all[1][2], all[1][3], all[1][4].end_row, all[1][4].end_col })
    assert.same("inline", all[1][4].virt_text_pos)
    assert.same(4, cells(all[1][4].virt_text))
  end)

  it("drops the rows of an image whose text was deleted", function()
    local buf = place({ width = 17, height = 57 })
    vim.api.nvim_buf_set_text(buf, 0, 2, 0, 5, { "" })
    assert.same({}, inline.rows(buf))
  end)
end)
