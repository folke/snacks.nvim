---@module 'luassert'

local Git = require("snacks.explorer.git")
local Tree = require("snacks.explorer.tree")

describe("explorer.git", function()
  local tmp ---@type string

  ---@param dir string
  local function init_repo(dir)
    vim.fn.mkdir(dir, "p")
    vim.fn.system({ "git", "init", "-q", dir })
    assert(vim.v.shell_error == 0)
  end

  ---@param cwd string
  local function update(cwd)
    local done = false
    local _update = Git._update
    Git._update = function(...)
      done = true
      return _update(...)
    end
    Git.update(cwd, { untracked = true })
    vim.wait(2000, function()
      return done
    end, 10)
    Git._update = _update
    return done
  end

  before_each(function()
    tmp = vim.fn.tempname()
    vim.fn.mkdir(tmp, "p")
    tmp = svim.fs.normalize(assert(vim.uv.fs_realpath(tmp)))
    Git.state = {}
  end)

  after_each(function()
    vim.fn.delete(tmp, "rf")
  end)

  for _, parent_is_repo in ipairs({ true, false }) do
    local name = parent_is_repo and "another repo" or "a regular directory"
    it("restores the status of a repo after visiting its parent in " .. name, function()
      local parent = tmp .. "/parent"
      local repo = parent .. "/repo"
      vim.fn.mkdir(parent, "p")
      if parent_is_repo then
        init_repo(parent)
      end
      init_repo(repo)
      vim.fn.writefile({ "ignored.txt" }, repo .. "/.gitignore")
      vim.fn.writefile({}, repo .. "/ignored.txt")

      assert.is_true(update(repo))
      assert.is_true(Tree:find(repo .. "/ignored.txt").ignored)

      assert.is_true(update(parent))
      update(repo)
      assert.is_true(Tree:find(repo .. "/ignored.txt").ignored)
    end)
  end

  it("does not refresh a repo again when nothing cleared its status", function()
    local repo = tmp .. "/repo"
    init_repo(repo)
    assert.is_true(update(repo))
    assert.is_false(Git.is_dirty(repo))
  end)
end)
