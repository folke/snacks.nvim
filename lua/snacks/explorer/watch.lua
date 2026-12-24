local M = {}

local Git = require("snacks.explorer.git")
local Tree = require("snacks.explorer.tree")

M._watches = {} ---@type table<string, uv.uv_fs_event_t>

local uv = vim.uv or vim.loop
local timer = assert(uv.new_timer())

---@param path string
---@param cb? fun(file:string, events: uv.fs_event_start.callback.events)
function M.start(path, cb)
  if M._watches[path] ~= nil then
    return
  end
  local handle = assert(vim.uv.new_fs_event())
  local ok, err = handle:start(path, {}, function(_, file, events)
    if cb then
      -- Handle nil filename (FreeBSD kqueue bug where filename may be unavailable)
      -- In that case, we just pass the path being watched
      cb(file and (path .. "/" .. file) or path, events)
    else
      Tree:refresh(path)
      M.refresh()
    end
  end)
  if not ok then
    Snacks.notify.error("Failed to watch " .. path .. ": " .. err)
    if not handle:is_closing() then
      handle:close()
    end
    return
  end
  M._watches[path] = handle
end

---@param path string
function M.stop(path)
  local handle = M._watches[path]
  if handle then
    if not handle:is_closing() then
      handle:close()
    end
    M._watches[path] = nil
  end
end

-- Stop all watches
function M.abort()
  for path in pairs(M._watches) do
    M.stop(path)
  end
end

-- batch updates and give explorer the time to update before the watcher
function M.refresh()
  timer:start(
    100,
    0,
    vim.schedule_wrap(function()
      local pickers = Snacks.picker.get({ source = "explorer", tab = false })
      for _, picker in ipairs(pickers) do
        if picker and not picker.closed and Tree:is_dirty(picker:cwd(), picker.opts) then
          picker.list:set_target()
          vim.schedule(function()
            if not picker or picker.closed then
              return
            end
            picker:find()
          end)
        end
      end
    end)
  )
end

function M.watch()
  -- Track used watches
  local used = {} ---@type table<string, boolean>

  local pickers = Snacks.picker.get({ source = "explorer", tab = false })
  local cwds = {} ---@type table<string, boolean>
  for _, picker in ipairs(pickers) do
    cwds[picker:cwd()] = true
  end

  for cwd in pairs(cwds) do
    local root = Snacks.git.get_root(cwd)
    if root then
      local gitdir = root .. "/.git"
      local stat = uv.fs_stat(gitdir)
      if stat and stat.type == "file" then
        -- Linked worktrees and submodules store the actual Git directory in a gitfile.
        local ok, lines = pcall(vim.fn.readfile, gitdir, "", 1)
        local path = ok and lines[1] and lines[1]:match("^gitdir: (.+)$")
        if path then
          local absolute = path:sub(1, 1) == "/" or (jit.os == "Windows" and path:match("^%a:[/\\]"))
          gitdir = svim.fs.normalize(absolute and path or root .. "/" .. path)
        end
        stat = uv.fs_stat(gitdir)
      end
      if stat and stat.type == "directory" then
        local function refresh()
          Git.refresh(root)
          M.refresh()
        end
        used[gitdir] = true
        M.start(gitdir, function(file)
          local name = vim.fs.basename(file)
          if file == gitdir or name == "index" or name == "HEAD" or name == "logs" then
            refresh()
          end
        end)
        -- A commit can update the current ref and reflog without touching the index.
        local logs = gitdir .. "/logs"
        local log_stat = uv.fs_stat(logs)
        if log_stat and log_stat.type == "directory" then
          used[logs] = true
          M.start(logs, function(file)
            if file == logs or vim.fs.basename(file) == "HEAD" then
              refresh()
            end
          end)
        end
      end
    end

    -- Watch open directories
    Tree:walk(Tree:find(cwd), function(node)
      if node.dir and node.open then
        used[node.path] = true
        M.start(node.path)
      end
    end)
  end

  -- Stop unused watches
  for path in pairs(M._watches) do
    if not used[path] then
      M.stop(path)
    end
  end
end

return M
