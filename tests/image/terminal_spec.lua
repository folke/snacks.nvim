---@module 'luassert'

local terminal = require("snacks.image.terminal")

local env_vars = {
  "TERM_PROGRAM",
  "TMUX",
  "ZELLIJ",
  "SSH_CLIENT",
  "SSH_CONNECTION",
  "SNACKS_RIO",
  "SNACKS_KITTY",
  "SNACKS_GHOSTTY",
  "SNACKS_WEZTERM",
  "SNACKS_TMUX",
  "SNACKS_ZELLIJ",
  "SNACKS_SSH",
}

local saved = {}

local function reset(term)
  terminal._env = nil
  terminal._terminal = { terminal = term or "unknown" }
  for _, e in ipairs(terminal.envs()) do
    e.detected = nil
  end
end

describe("image.terminal.env", function()
  before_each(function()
    for _, name in ipairs(env_vars) do
      saved[name] = vim.env[name]
      vim.env[name] = nil
    end
    reset()
  end)

  after_each(function()
    for _, name in ipairs(env_vars) do
      vim.env[name] = saved[name]
    end
    reset()
  end)

  it("detects rio from XTVERSION", function()
    reset("rio 0.5.27")
    local env = terminal.env()
    assert.equals("rio", env.name)
    assert.is_true(env.supported)
    assert.is_true(env.placeholders)
  end)

  it("detects rio from TERM_PROGRAM", function()
    vim.env.TERM_PROGRAM = "rio"
    reset("unknown")
    local env = terminal.env()
    assert.equals("rio", env.name)
    assert.is_true(env.supported)
    assert.is_true(env.placeholders)
  end)

  it("supports SNACKS_RIO override", function()
    vim.env.SNACKS_RIO = "true"
    reset("unknown")
    assert.is_true(terminal.env().supported)

    vim.env.SNACKS_RIO = "false"
    reset("rio 0.5.27")
    local env = terminal.env()
    assert.equals("", env.name)
    assert.is_nil(env.supported)
  end)

  it("keeps detection for other supported terminals", function()
    reset("kitty 0.40.0")
    local env = terminal.env()
    assert.equals("kitty", env.name)
    assert.is_true(env.supported)
    assert.is_true(env.placeholders)

    reset("ghostty 1.1.0")
    env = terminal.env()
    assert.equals("ghostty", env.name)
    assert.is_true(env.supported)
    assert.is_true(env.placeholders)

    reset("WezTerm 20240203")
    env = terminal.env()
    assert.equals("wezterm", env.name)
    assert.is_true(env.supported)
    assert.is_false(env.placeholders)
  end)
end)
