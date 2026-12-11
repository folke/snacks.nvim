---@module 'luassert'

local convert = require("snacks.image.convert")

local dir = vim.fn.tempname()
vim.fn.mkdir(dir, "p")
Snacks.image.config.cache = dir .. "/cache"

---@param file string
---@param content string
---@param mtime number seconds since the epoch
local function write(file, content, mtime)
  vim.fn.writefile({ content }, file, "b")
  assert(vim.uv.fs_utime(file, mtime, mtime))
end

describe("image.convert.stamp", function()
  local src = dir .. "/stamp.pdf"

  it("is nil for URIs and missing files", function()
    assert.is_nil(convert.stamp("https://example.com/a.png"))
    assert.is_nil(convert.stamp(dir .. "/missing.png"))
  end)

  it("changes with the modification time and the size", function()
    write(src, "x", 1000)
    local stamp = convert.stamp(src)
    assert.are.equal(stamp, convert.stamp(src))
    write(src, "x", 2000)
    assert.are_not.equal(stamp, convert.stamp(src))
    stamp = convert.stamp(src)
    write(src, "xy", 2000)
    assert.are_not.equal(stamp, convert.stamp(src))
  end)
end)

describe("image.convert cache files", function()
  local src = dir .. "/doc.pdf"

  ---@return string[]
  local function files()
    return vim.tbl_map(function(step)
      return step.file
    end, convert.convert({ src = src }).steps)
  end

  it("stay the same while the source is unchanged", function()
    write(src, "x", 1000)
    assert.are.same(files(), files())
  end)

  it("change when the source changes", function()
    write(src, "x", 1000)
    local before = files()
    write(src, "x", 2000)
    local after = files()
    for i = 1, #before do
      assert.are_not.equal(before[i], after[i])
    end
  end)

  it("are named as before for URIs", function()
    local url = "https://example.com/a.png"
    local c = convert.convert({ src = url })
    assert.are.equal(vim.fn.sha256(url .. 0):sub(1, 8) .. "-example.com-a.png", c.prefix)
  end)
end)

describe("image.image.new", function()
  local terminal = Snacks.image.terminal
  local request = terminal.request
  local src = dir .. "/shown.png"

  -- A PNG is shown without conversion. Write the output of its identify step,
  -- so the image is ready without running ImageMagick.
  ---@param content string
  ---@param mtime number
  local function write_png(content, mtime)
    write(src, content, mtime)
    local steps = convert.convert({ src = src }).steps
    vim.fn.mkdir(Snacks.image.config.cache, "p")
    vim.fn.writefile({ "PNG 1x1 72x72" }, steps[#steps].file)
  end

  before_each(function()
    terminal.request = function() end
  end)

  after_each(function()
    terminal.request = request
  end)

  it("reuses the image of an unchanged file", function()
    write_png("x", 1000)
    assert.are.equal(Snacks.image.image.new(src), Snacks.image.image.new(src))
  end)

  it("creates a new image when the file changes", function()
    write_png("x", 1000)
    local before = Snacks.image.image.new(src)
    write_png("xy", 2000)
    local after = Snacks.image.image.new(src)
    assert.are_not.equal(before.id, after.id)
  end)
end)

describe("image.buf.refresh", function()
  local buf_mod = require("snacks.image.buf")
  local src = dir .. "/shown.pdf"
  local attach = buf_mod.attach
  local attached ---@type number[]
  local buf ---@type number

  before_each(function()
    attached = {}
    buf_mod.attach = function(b)
      attached[#attached + 1] = b
    end
    write(src, "x", 1000)
    buf = vim.api.nvim_create_buf(true, false)
    vim.api.nvim_buf_set_name(buf, src)
    vim.b[buf].snacks_image_stamp = buf_mod.stamp(buf)
  end)

  after_each(function()
    buf_mod.attach = attach
    vim.api.nvim_buf_delete(buf, { force = true })
  end)

  it("leaves an unchanged image alone", function()
    buf_mod.refresh(buf)
    assert.are.same({}, attached)
  end)

  it("attaches a changed image again", function()
    write(src, "xy", 2000)
    buf_mod.refresh(buf)
    assert.are.same({ buf }, attached)
  end)

  it("leaves a buffer it didn't attach by name alone", function()
    vim.b[buf].snacks_image_stamp = nil
    write(src, "xy", 2000)
    buf_mod.refresh(buf)
    assert.are.same({}, attached)
  end)
end)
