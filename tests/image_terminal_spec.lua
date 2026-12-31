---@module 'luassert'

local terminal = require("snacks.image.terminal")

describe("image.terminal in tmux", function()
  local system, tmux = vim.fn.system, vim.env.TMUX
  local state = { env = terminal._env, terminal = terminal._terminal, transform = terminal.transform }
  local overrides = {} ---@type table<string, string>
  local client ---@type string

  before_each(function()
    for _, name in ipairs({ "SNACKS_GHOSTTY", "SNACKS_KITTY", "SNACKS_WEZTERM" }) do
      overrides[name] = vim.env[name]
      vim.env[name] = nil
    end
    vim.env.TMUX = "/tmp/tmux-test,1,0"
    terminal._env, terminal._terminal = nil, nil
    vim.fn.system = function(cmd)
      if cmd[2] == "show" then
        return "extended-keys on\n"
      end
      return cmd[2] == "display-message" and client .. "\n" or ""
    end
  end)

  after_each(function()
    vim.fn.system, vim.env.TMUX = system, tmux
    terminal._env, terminal._terminal, terminal.transform = state.env, state.terminal, state.transform
    for name, value in pairs(overrides) do
      vim.env[name] = value
    end
  end)

  ---@param termname string
  ---@param termtype string
  ---@param age? number seconds since the client attached
  local function attach(termname, termtype, age)
    client = ("%s|%d|%s"):format(termname, os.time() - (age or 60), termtype)
  end

  it("knows a terminal by its XTVERSION reply", function()
    attach("xterm-256color", "ghostty 1.2.0")
    assert.is_true(terminal.env().supported)
    assert.are.equal("ghostty", terminal._terminal.terminal)
    assert.are.equal("1.2.0", terminal._terminal.version)
  end)

  it("knows a terminal by its $TERM", function()
    attach("xterm-kitty", "")
    assert.is_true(terminal.env().supported)
    attach("xterm-ghostty", "other 1")
    terminal._env, terminal._terminal = nil, nil
    assert.is_true(terminal.env().supported)
  end)

  it("remembers an unsupported terminal", function()
    attach("xterm-256color", "foot(1.20.0)")
    assert.is_nil(terminal.env().supported)
    attach("xterm-256color", "ghostty 1")
    assert.is_nil(terminal.env().supported)
  end)

  it("remembers a terminal that never replies", function()
    attach("xterm-256color", "")
    assert.is_nil(terminal.env().supported)
    assert.is_false(terminal.undecided())
  end)

  it("asks again until a client is attached and has replied", function()
    client = "||"
    assert.is_nil(terminal.env().supported)
    assert.is_true(terminal.undecided())
    attach("xterm-256color", "", 0)
    assert.is_nil(terminal.env().supported)
    assert.is_true(terminal.undecided())
    attach("xterm-256color", "ghostty 1", 0)
    assert.is_true(terminal.env().supported)
    assert.is_false(terminal.undecided())
  end)

  it("attaches to a document once a client is attached", function()
    local new, attached = Snacks.image.inline.new, {} ---@type number[]
    Snacks.image.inline.new = function(buf)
      attached[#attached + 1] = buf
    end
    local buf = vim.api.nvim_create_buf(true, false)
    vim.api.nvim_set_current_buf(buf)
    client = "||"
    Snacks.image.doc._attach(buf)
    assert.are.same({}, attached)
    attach("xterm-256color", "ghostty 1")
    for _ = 1, 2 do
      vim.api.nvim_exec_autocmds("CursorMoved", { buffer = buf })
      vim.wait(50)
    end
    Snacks.image.inline.new = new
    vim.api.nvim_buf_delete(buf, { force = true })
    assert.are.same({ buf }, attached)
  end)
end)
