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

-- A PNG is shown without conversion. Write the output of its identify step,
-- so the image is ready without running ImageMagick.
---@param src string
---@param content string
---@param mtime number
---@param replace? boolean
local function write_png(src, content, mtime, replace)
  write(replace and src .. ".tmp" or src, content, mtime)
  if replace then
    assert(vim.uv.fs_rename(src .. ".tmp", src))
  end
  local steps = convert.convert({ src = src }).steps
  vim.fn.mkdir(Snacks.image.config.cache, "p")
  vim.fn.writefile({ "PNG 1x1 72x72" }, steps[#steps].file)
end

describe("image.image.new", function()
  local terminal = Snacks.image.terminal
  local request = terminal.request
  local src = dir .. "/shown.png"

  before_each(function()
    terminal.request = function() end
  end)

  after_each(function()
    terminal.request = request
  end)

  it("reuses the image of an unchanged file", function()
    write_png(src, "x", 1000)
    assert.are.equal(Snacks.image.image.new(src), Snacks.image.image.new(src))
  end)

  it("creates a new image when the file changes", function()
    write_png(src, "x", 1000)
    local before = Snacks.image.image.new(src)
    write_png(src, "xy", 2000)
    local after = Snacks.image.image.new(src)
    assert.are_not.equal(before.id, after.id)
  end)
end)

describe("image.inline", function()
  local terminal = Snacks.image.terminal
  local request, env = terminal.request, terminal._env
  local new_fs_event = vim.uv.new_fs_event
  local buf ---@type number
  local src ---@type string
  local inline ---@type snacks.image.inline

  before_each(function()
    terminal._env = { name = "test", placeholders = true }
    terminal.request = function() end
    buf = vim.api.nvim_create_buf(true, false)
    src = dir .. "/inline-" .. buf .. ".png"
    write_png(src, "x", 1000)
    vim.api.nvim_buf_set_name(buf, dir .. "/note-" .. buf .. ".md")
    vim.api.nvim_set_current_buf(buf)
    vim.bo[buf].filetype = "markdown"
    local link = "![](" .. vim.fs.basename(src) .. ")"
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "Note", "", link, "", link, "" })
    vim.cmd.redraw()
  end)

  after_each(function()
    vim.uv.new_fs_event = new_fs_event
    vim.api.nvim_buf_delete(buf, { force = true })
    Snacks.image.placement.clean(buf)
    terminal.request, terminal._env = request, env
  end)

  -- Both references should share one image and each have its own placement.
  local function shown()
    local stamp = convert.stamp(src)
    local image ---@type snacks.Image
    assert(vim.wait(2000, function()
      local placements = vim.tbl_values(inline:visible())
      if #placements == 2 then
        image = placements[1].img
        return image == placements[2].img and image._convert.stamp == stamp
      end
    end))
    return image
  end

  it("refreshes idle embeds after a replacement and a subsequent overwrite", function()
    inline = Snacks.image.inline.new(buf)
    local first = shown()
    write_png(src, "y", 2000, true)
    local second = shown()
    assert.are.same({}, first.placements)
    write_png(src, "zz", 2000)
    shown()
    assert.are.same({}, second.placements)
  end)

  it("keeps watching a missing image until it returns", function()
    inline = Snacks.image.inline.new(buf)
    local first = shown()
    vim.uv.fs_unlink(src)
    assert(vim.wait(2000, function()
      return next(first.placements) == nil
    end))
    assert.is_not_nil(next(inline.watches))
    write_png(src, "returned", 3000)
    shown()
  end)

  it("checks again on window entry when watching is unavailable", function()
    vim.uv.new_fs_event = function() end
    inline = Snacks.image.inline.new(buf)
    local first = shown()
    vim.cmd.new()
    write_png(src, "y", 2000)
    vim.cmd.close()
    shown()
    assert.are.same({}, first.placements)
  end)

  it("stops watching a hidden note and refreshes it when shown again", function()
    inline = Snacks.image.inline.new(buf)
    local first = shown()
    local handle = assert(vim.tbl_values(inline.watches)[1])
    vim.cmd.enew()
    assert.is_true(handle:is_closing())
    write_png(src, "y", 2000)
    vim.api.nvim_set_current_buf(buf)
    vim.cmd.redraw()
    shown()
    assert.are.same({}, first.placements)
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

  it("reattaches a previously missing image", function()
    vim.b[buf].snacks_image_stamp = false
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
