---@class snacks.image.inline
---@field buf number
---@field imgs table<number, snacks.image.Placement>
---@field idx table<number, snacks.image.Placement>
---@field watches table<string, uv.uv_fs_event_t>
---@field files table<string, table<string, boolean>>
---@field refresh fun()
local M = {}
M.__index = M
local uv = vim.uv or vim.loop

function M.new(buf)
  local self = setmetatable({}, M)
  self.buf = buf
  self.imgs = {}
  self.idx = {}
  self.watches = {}
  local group = vim.api.nvim_create_augroup("snacks.image.inline." .. buf, { clear = true })

  self.refresh = Snacks.util.debounce(function()
    if vim.api.nvim_buf_is_loaded(buf) then
      self:update()
    end
  end, { ms = 100 })

  local function unwatch()
    self:watch({})
  end
  vim.api.nvim_create_autocmd("BufHidden", { group = group, buffer = buf, callback = unwatch })
  vim.api.nvim_create_autocmd({ "BufWritePost", "WinScrolled", "BufWinEnter", "WinEnter" }, {
    group = group,
    buffer = buf,
    callback = vim.schedule_wrap(self.refresh),
  })
  vim.api.nvim_create_autocmd({ "ModeChanged", "CursorMoved" }, {
    group = group,
    buffer = buf,
    callback = function(ev)
      if ev.buf == self.buf and ev.buf == vim.api.nvim_get_current_buf() then
        self:conceal()
      end
    end,
  })
  vim.api.nvim_buf_attach(buf, false, {
    on_lines = self.refresh,
    on_detach = unwatch,
  })
  vim.schedule(self.refresh)
  return self
end

-- Watch directories so that replacing a file by renaming another over it
-- doesn't lose the watch. Only changes to visible images need a refresh.
---@param files table<string, table<string, boolean>> directory -> basenames
function M:watch(files)
  self.files = files
  for dir, handle in pairs(self.watches) do
    if not files[dir] then
      Snacks.util.stop(handle)
      self.watches[dir] = nil
    end
  end
  for dir in pairs(files) do
    if not self.watches[dir] then
      local function on_change(err, file)
        local names = self.files[dir]
        if not err and names and (not file or names[file]) then
          self.refresh()
        end
      end
      local handle = uv.new_fs_event()
      if handle and handle:start(dir, {}, on_change) then
        self.watches[dir] = handle
      else
        Snacks.util.stop(handle)
      end
    end
  end
end

function M:conceal()
  local mode = vim.fn.mode():sub(1, 1):lower() ---@type string
  for _, img in pairs(self.imgs) do
    img:show()
  end
  if vim.wo.concealcursor:find(mode) then
    return
  end
  local from, to = vim.fn.line("v"), vim.fn.line(".")
  from, to = math.min(from, to), math.max(from, to)
  local hide = self:get(from, to)
  for _, img in pairs(hide) do
    if img.opts.conceal then
      img:hide()
    end
  end
end

function M:visible()
  local ret = {} ---@type table<number, snacks.image.Placement>
  for _, win in ipairs(vim.fn.win_findbuf(self.buf)) do
    local info = vim.fn.getwininfo(win)[1]
    for k, v in pairs(self:get(math.max(info.topline - 1, 1), info.botline)) do
      ret[k] = v
    end
  end
  return ret
end

---@param from number 1-indexed inclusive
---@param to number 1-indexed inclusive
function M:get(from, to)
  local ret = {} ---@type table<number, snacks.image.Placement>
  local marks = vim.api.nvim_buf_get_extmarks(self.buf, Snacks.image.placement.ns, { from - 1, 0 }, { to, -1 }, {
    overlap = true,
    hl_name = false,
  })
  for _, m in ipairs(marks) do
    local p = self.idx[m[1]] ---@type snacks.image.Placement?
    if p and not self.imgs[p.id] then
      self.idx[m[1]] = nil
      p = nil
    end
    if p then
      ret[p.id] = p
    end
  end
  return ret
end

function M:update()
  local conceal = Snacks.image.config.doc.conceal
  conceal = type(conceal) ~= "function" and function()
    return conceal
  end or conceal
  Snacks.image.doc.find_visible(self.buf, function(imgs)
    if not vim.api.nvim_buf_is_loaded(self.buf) or #vim.fn.win_findbuf(self.buf) == 0 then
      return
    end
    local visible = self:visible()
    local files = {} ---@type table<string, table<string, boolean>>
    local stats = { new = 0, del = 0, update = 0 }
    -- Check each image once, even when it has several placements.
    local stale = {} ---@type table<snacks.Image, boolean>
    for _, p in pairs(visible) do
      local c = p.img._convert
      if c and stale[p.img] == nil then
        stale[p.img] = c.stamp ~= Snacks.image.convert.stamp(c.src)
      end
    end
    for _, i in ipairs(imgs) do
      local src = Snacks.image.convert.norm((Snacks.image.convert.get_page(i.src)))
      local missing = not i.content and not Snacks.image.convert.is_uri(src) and not uv.fs_stat(src)
      if missing then
        local dir = vim.fs.dirname(src)
        files[dir] = files[dir] or {}
        files[dir][vim.fs.basename(src)] = true
      else
        local img ---@type snacks.image.Placement?
        for v, o in pairs(visible) do
          if o.img.src == i.src and not stale[o.img] then
            img = o
            visible[v] = nil
            break
          end
        end
        if not img then
          stats.new = stats.new + 1
          img = Snacks.image.placement.new(
            self.buf,
            i.src,
            Snacks.config.merge({}, Snacks.image.config.doc, {
              pos = i.pos,
              range = i.range,
              inline = true,
              conceal = vim.b[self.buf].snacks_image_conceal or conceal(i.lang, i.type),
              type = i.type,
              ---@param p snacks.image.Placement
              on_update = function(p)
                for _, eid in ipairs(p.eids) do
                  self.idx[eid] = p
                end
              end,
            })
          )
          for _, eid in ipairs(img.eids) do
            self.idx[eid] = img
          end
          self.imgs[img.id] = img
        else
          stats.update = stats.update + 1
          img.opts.pos = i.pos
          img.opts.range = i.range
          img:update()
        end
        local c = img.img._convert
        if c and not Snacks.image.convert.is_uri(c.src) and not i.content then
          local dir = vim.fs.dirname(c.src)
          files[dir] = files[dir] or {}
          files[dir][vim.fs.basename(c.src)] = true
        end
      end
    end
    self:watch(files)
    for _, img in pairs(visible) do
      stats.del = stats.del + 1
      for _, eid in ipairs(img.eids) do
        self.idx[eid] = nil
      end
      img:close()
      self.imgs[img.id] = nil
    end
    for k, v in pairs(stats) do
      stats[k] = v > 0 and v or nil
    end
    -- Snacks.notify(
    --   vim.inspect({ all = vim.tbl_count(self.imgs), stats = stats }),
    --   { ft = "lua", id = "snacks.image.inline" }
    -- )
  end)
end

return M
