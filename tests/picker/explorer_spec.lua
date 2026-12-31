local Config = require("snacks.picker.config")
local Explorer = require("snacks.picker.source.explorer")

describe("explorer tree and filename_only", function()
  local function make_ctx(opts, searching)
    local picker = {
      opts = opts,
      matcher = { opts = {} },
      list = {
        set_target = function() end,
      },
      cwd = function()
        return vim.uv.cwd()
      end,
    }
    -- Pre-populate state to avoid opening UI windows or file watchers
    Explorer._state[picker] = setmetatable({}, {
      __index = {
        setup = function()
          return searching
        end,
      },
    })
    return {
      picker = picker,
      filter = {
        cwd = vim.uv.cwd(),
        search = "",
        is_empty = function()
          return not searching
        end,
      },
      opts = function(_, o)
        return setmetatable(o or {}, { __index = opts })
      end,
    }
  end

  it("sets filename_only based on tree option by default", function()
    local opts_true = Config.get({ source = "explorer", tree = true })
    assert.is_true(opts_true.formatters.file.filename_only)

    local opts_false = Config.get({ source = "explorer", tree = false })
    assert.is_false(opts_false.formatters.file.filename_only)
  end)

  it("preserves explicit user filename_only = false even when tree = true", function()
    local opts = Config.get({
      source = "explorer",
      tree = true,
      formatters = { file = { filename_only = false } },
    })
    assert.is_false(opts.formatters.file.filename_only)

    -- Should stay false in both browse and search modes
    local ctx_browse = make_ctx(opts, false)
    Explorer.explorer(opts, ctx_browse)
    assert.is_false(opts.formatters.file.filename_only)

    local ctx_search = make_ctx(opts, true)
    Explorer.explorer(opts, ctx_search)
    assert.is_false(opts.formatters.file.filename_only)
  end)

  it("updates filename_only dynamically when toggling opts.tree", function()
    local opts = Config.get({ source = "explorer", tree = true, git_status = false, diagnostics = false })
    assert.is_true(opts.formatters.file.filename_only)

    -- Searching with tree = true -> filename_only = true, keep_parents = true
    local ctx = make_ctx(opts, true)
    Explorer.explorer(opts, ctx)
    assert.is_true(opts.formatters.file.filename_only)
    assert.is_true(ctx.picker.matcher.opts.keep_parents)

    -- Dynamically toggle tree = false while searching -> filename_only = false, keep_parents = false
    opts.tree = false
    Explorer.explorer(opts, ctx)
    assert.is_false(opts.formatters.file.filename_only)
    assert.is_false(ctx.picker.matcher.opts.keep_parents)

    -- Dynamically toggle back tree = true while searching -> filename_only = true, keep_parents = true
    opts.tree = true
    Explorer.explorer(opts, ctx)
    assert.is_true(opts.formatters.file.filename_only)
    assert.is_true(ctx.picker.matcher.opts.keep_parents)
  end)

  it("uses filename_only = true for tree browse mode even when tree = false for search", function()
    local opts = Config.get({ source = "explorer", tree = false, git_status = false, diagnostics = false })
    assert.is_false(opts.formatters.file.filename_only)

    local ctx_browse = make_ctx(opts, false)
    Explorer.explorer(opts, ctx_browse)
    assert.is_true(opts.formatters.file.filename_only)

    local ctx_search = make_ctx(opts, true)
    Explorer.explorer(opts, ctx_search)
    assert.is_false(opts.formatters.file.filename_only)
  end)
end)
