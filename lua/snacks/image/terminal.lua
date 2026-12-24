---@class snacks.image.terminal
---@field transform? fun(data: string): string
local M = {}

local size ---@type snacks.image.terminal.Dim?
---@type snacks.image.Env[]
local environments = {
  {
    name = "kitty",
    terminal = "kitty",
    supported = true,
    placeholders = true,
  },
  {
    name = "ghostty",
    terminal = "ghostty",
    supported = true,
    placeholders = true,
  },
  {
    name = "wezterm",
    terminal = "wezterm",
    supported = true,
    placeholders = false,
  },
  {
    name = "tmux",
    env = { TERM = "tmux", TMUX = true },
    setup = function()
      pcall(vim.fn.system, { "tmux", "set", "-p", "allow-passthrough", "all" })
    end,
    transform = function(data)
      return ("\027Ptmux;" .. data:gsub("\027", "\027\027")) .. "\027\\"
    end,
  },
  { name = "zellij", env = { TERM = "zellij", ZELLIJ = true }, supported = false, placeholders = false },
  { name = "ssh", env = { SSH_CLIENT = true, SSH_CONNECTION = true }, remote = true },
}

M._env = nil ---@type snacks.image.Env?

M._terminal = nil ---@type snacks.image.Terminal?

vim.api.nvim_create_autocmd("VimResized", {
  group = vim.api.nvim_create_augroup("snacks.image.terminal", { clear = true }),
  callback = function()
    size = nil
  end,
})

function M.size()
  if size then
    return size
  end
  local ffi = require("ffi")
  ffi.cdef([[
    typedef struct {
      unsigned short row;
      unsigned short col;
      unsigned short xpixel;
      unsigned short ypixel;
    } winsize;
    int ioctl(int, int, ...);
  ]])

  local TIOCGWINSZ = nil
  if vim.fn.has("linux") == 1 then
    TIOCGWINSZ = 0x5413
  elseif vim.fn.has("mac") == 1 or vim.fn.has("bsd") == 1 then
    TIOCGWINSZ = 0x40087468
  end

  local dw, dh = 9, 18
  ---@class snacks.image.terminal.Dim
  size = {
    width = vim.o.columns * dw,
    height = vim.o.lines * dh,
    columns = vim.o.columns,
    rows = vim.o.lines,
    cell_width = dw,
    cell_height = dh,
    scale = dw / 8,
  }

  pcall(function()
    ---@type { row: number, col: number, xpixel: number, ypixel: number }
    local sz = ffi.new("winsize")
    if ffi.C.ioctl(1, TIOCGWINSZ, sz) ~= 0 or sz.col == 0 or sz.row == 0 then
      return
    end
    size = {
      width = sz.xpixel,
      height = sz.ypixel,
      columns = sz.col,
      rows = sz.row,
      cell_width = sz.xpixel / sz.col,
      cell_height = sz.ypixel / sz.row,
      -- try to guess dpi scale
      scale = math.max(1, sz.xpixel / sz.col / 8),
    }
  end)

  return size
end

function M.envs()
  return environments
end

function M.env()
  if M._env then
    return M._env
  end
  if not M._terminal or M._terminal.undecided then
    M.detect()
  end
  local env = { ---@type snacks.image.Env
    name = "",
    env = {},
  }
  for _, e in ipairs(environments) do
    local override = os.getenv("SNACKS_" .. e.name:upper())
    if override then
      e.detected = override ~= "0" and override ~= "false"
    else
      if e.terminal and M._terminal and M._terminal.terminal then
        e.detected = M._terminal.terminal:lower():find(e.terminal:lower()) ~= nil
      end
      if not e.detected then
        for k, v in pairs(e.env or {}) do
          local val = os.getenv(k)
          if val and (v == true or val:find(v)) then
            e.detected = true
            break
          end
        end
      end
    end
    if e.detected then
      env.name = env.name .. "/" .. e.name
      if e.supported ~= nil then
        env.supported = e.supported
      end
      if e.placeholders ~= nil then
        env.placeholders = e.placeholders
      end
      env.transform = e.transform or env.transform
      env.remote = e.remote or env.remote
      if e.setup then
        e.setup()
      end
    end
  end
  env.name = env.name:gsub("^/", "")
  if not M._terminal.undecided then
    M._env = env
  end
  return env
end

--- Whether tmux couldn't tell yet which terminal it runs in. The next detection asks again.
function M.undecided()
  M.env()
  return M._terminal ~= nil and M._terminal.undecided or false
end

---@param opts table<string, string|number>|{data?: string}
function M.request(opts)
  opts.q = opts.q ~= false and (opts.q or 2) or nil -- silence all
  local msg = {} ---@type string[]
  for k, v in pairs(opts) do
    if k ~= "data" then
      table.insert(msg, string.format("%s=%s", k, v))
    end
  end
  msg = { table.concat(msg, ",") }
  if opts.data then
    msg[#msg + 1] = ";"
    msg[#msg + 1] = tostring(opts.data)
  end
  local data = "\27_G" .. table.concat(msg) .. "\27\\"
  if Snacks.image.config.debug.request and opts.m ~= 1 then
    Snacks.debug.inspect(opts)
  end
  M.write(data)
end

---@param pos {[1]: number, [2]: number}
function M.set_cursor(pos)
  M.write("\27[" .. pos[1] .. ";" .. (pos[2] + 1) .. "H")
end

function M.write(data)
  data = M.transform and M.transform(data) or data
  if vim.api.nvim_ui_send then
    vim.api.nvim_ui_send(data)
  else
    io.stdout:write(data)
  end
end

--- Detect terminal capabilities
--- Will call the callback when detection is complete,
--- or block until detection is complete if no callback is provided.
---@param cb? fun(term: snacks.image.Terminal)
function M.detect(cb)
  if cb then -- async
    return M._detect(cb)
  end
  -- sync
  local detected = false
  M.detect(function()
    detected = true
  end)
  vim.wait(1500, function()
    return detected
  end, 10)
end

--- Asks tmux which terminal its client runs in.
---@return {terminal: string, version: string, undecided: boolean}?
function M.tmux_client()
  local format = "#{client_termname}|#{client_created}|#{client_termtype}"
  local ok, out = pcall(vim.fn.system, { "tmux", "display-message", "-p", format })
  local termname, created, termtype = (ok and out or ""):match("^([^|]*)|(%d*)|([^\n]*)")
  if not termname then
    return
  end
  local name = termname:gsub("^xterm%-", "")
  for _, e in ipairs(environments) do
    if e.terminal and name:lower():find(e.terminal, 1, true) then
      return { terminal = name, version = "unknown", undecided = false }
    end
  end
  -- `client_termname` is only the client's $TERM, often xterm-256color over SSH.
  -- `client_termtype` is its XTVERSION reply, such as "ghostty 1.2.0".
  local term, version = termtype:match("^(%S+)%s*(.*)$")
  if term then
    return { terminal = term, version = version, undecided = false }
  end
  -- Without a client, or before a new one replies, there is no answer yet.
  local age = os.time() - (tonumber(created) or os.time())
  return { terminal = name, version = "unknown", undecided = age < 5 }
end

---@param cb fun(term: snacks.image.Terminal)
function M._detect(cb)
  if M._terminal and not M._terminal.undecided then
    if M._terminal.pending then
      table.insert(M._terminal.pending, cb)
      return
    end
    return cb(M._terminal)
  end

  ---@class snacks.image.Terminal
  ---@field terminal? string
  ---@field version? string
  ---@field supported? boolean
  ---@field placeholders? boolean
  ---@field undecided? boolean tmux had no answer yet, so detect again next time
  local ret = {
    terminal = "unknown",
    version = "unknown",
    pending = { cb }, ---@type fun(term: snacks.image.Terminal)[]
  }
  M._terminal = ret

  local timer = assert(vim.uv.new_timer())

  local function on_done()
    if timer and not timer:is_closing() then
      timer:stop()
      timer:close()
    end
    vim.schedule(function()
      local todo = ret.pending or {}
      ret.pending = nil
      for _, c in ipairs(todo) do
        c(ret)
      end
    end)
  end

  if vim.env.TMUX then
    pcall(vim.fn.system, { "tmux", "set", "-p", "allow-passthrough", "all" })
    M.transform = function(data)
      return ("\027Ptmux;" .. data:gsub("\027", "\027\027")) .. "\027\\"
    end
    -- NOTE: When tmux has extended-keys enabled, Neovim's TermResponse autocmd doesn't fire.
    -- Terminal response sequences leak as literal text instead of being captured.
    -- Workaround: Query tmux directly for the terminal name instead of sending escape sequences.
    -- See: https://github.com/folke/snacks.nvim/issues/2332
    local ok, out = pcall(vim.fn.system, { "tmux", "show", "-g", "extended-keys" })
    if ok and vim.trim(out):find(" on$") then
      local client = M.tmux_client()
      if client then
        ret.terminal, ret.version, ret.undecided = client.terminal, client.version, client.undecided
        return vim.schedule(on_done)
      end
    end
  end

  local id = vim.api.nvim_create_autocmd("TermResponse", {
    group = vim.api.nvim_create_augroup("image.terminal.detect", { clear = true }),
    callback = function(ev)
      local data = ev.data.sequence ---@type string
      local term, version = data:match("P>|(%S+)%s*(.*)")
      if not (term and version) then
        return
      end
      ret.terminal = term
      ret.version = version
      vim.schedule(on_done)
      return true -- delete autocmd
    end,
  })

  timer:start(1000, 0, function()
    vim.schedule(function()
      pcall(vim.api.nvim_del_autocmd, id)
    end)
    on_done()
  end)

  M.write("\27[>q")
end

return M
