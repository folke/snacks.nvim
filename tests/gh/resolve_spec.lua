describe("gh.resolve_thread", function()
  local Actions = require("snacks.gh.actions")
  local Render = require("snacks.gh.render")

  ---@param opts? {isResolved?: boolean, viewerCanResolve?: boolean, viewerCanUnresolve?: boolean}
  local function pr(opts)
    opts = opts or {}
    ---@type snacks.gh.review.Thread
    local thread = {
      id = "PRRT_thread",
      diffSide = "RIGHT",
      isResolved = opts.isResolved or false,
      viewerCanResolve = opts.viewerCanResolve ~= false,
      viewerCanUnresolve = opts.viewerCanUnresolve ~= false,
      comments = { { id = "PRRC_root", databaseId = 11 }, { id = "PRRC_reply", databaseId = 12 } },
    }
    return {
      repo = "owner/repo",
      number = 1,
      type = "pr",
      author = "author",
      reviewThreads = { thread },
    }
  end

  describe("actions", function()
    local resolve = Actions.actions.gh_resolve_thread
    local unresolve = Actions.actions.gh_unresolve_thread
    local run = Actions.run
    local buf ---@type number

    --- Shows a PR buffer like the one from `Snacks.gh`, with a review comment on line 2
    ---@param comment_id? number
    local function show(comment_id)
      buf = vim.api.nvim_create_buf(false, true)
      vim.b[buf].snacks_gh = { repo = "owner/repo", number = 1, type = "pr" }
      local ns = vim.api.nvim_create_namespace("snacks.test.gh")
      Snacks.picker.highlight.render(buf, ns, {
        { { "PR body" } },
        { { "review comment" }, { "", meta = comment_id and { comment_id = comment_id } or nil } },
      })
      vim.api.nvim_win_set_buf(0, buf)
      vim.api.nvim_win_set_cursor(0, { 2, 0 })
    end

    after_each(function()
      Actions.run = run
      if buf and vim.api.nvim_buf_is_valid(buf) then
        vim.api.nvim_buf_delete(buf, { force = true })
      end
    end)

    it("offers resolve only for an open thread", function()
      show(11)
      assert.is_true(resolve.enabled(pr(), {}))
      assert.is_false(unresolve.enabled(pr(), {}))
    end)

    it("offers unresolve only for a resolved thread", function()
      show(11)
      assert.is_false(resolve.enabled(pr({ isResolved = true }), {}))
      assert.is_true(unresolve.enabled(pr({ isResolved = true }), {}))
    end)

    it("finds the thread from a reply in it", function()
      show(12)
      assert.is_true(resolve.enabled(pr(), {}))
    end)

    it("respects the viewer permissions", function()
      show(11)
      assert.is_false(resolve.enabled(pr({ viewerCanResolve = false }), {}))
      assert.is_false(unresolve.enabled(pr({ isResolved = true, viewerCanUnresolve = false }), {}))
    end)

    it("is not offered on a line without a review comment", function()
      show(nil)
      assert.is_false(resolve.enabled(pr(), {}))
      assert.is_false(unresolve.enabled(pr({ isResolved = true }), {}))
    end)

    it("is not offered for a comment of another thread", function()
      show(99)
      assert.is_false(resolve.enabled(pr(), {}))
    end)

    for _, case in ipairs({
      { action = "gh_resolve_thread", mutation = "resolveReviewThread", resolved = false },
      { action = "gh_unresolve_thread", mutation = "unresolveReviewThread", resolved = true },
    }) do
      it("runs the " .. case.mutation .. " mutation for the thread", function()
        show(11)
        local called ---@type snacks.gh.cli.Action?
        Actions.run = function(_, action)
          called = action
        end
        Actions.actions[case.action].action(pr({ isResolved = case.resolved }), {})
        assert.is_not_nil(called)
        assert.equals("graphql", called.api.endpoint)
        assert.is_not_nil(called.api.input.query:find(case.mutation .. "(", 1, true))
        assert.same({ threadId = "PRRT_thread" }, called.api.input.variables)
      end)
    end
  end)

  describe("render", function()
    ---@param resolved boolean
    local function render(resolved)
      local item = pr({ isResolved = resolved })
      ---@type snacks.gh.render.ctx
      local ctx = {
        item = item,
        opts = Snacks.gh.config(),
        comment_skip = {},
        is_review = true,
        diff = false,
        markdown = false,
      }
      ---@type snacks.gh.Comment
      local comment = {
        id = "PRRC_root",
        databaseId = 11,
        author = { login = "reviewer" },
        authorAssociation = "NONE",
        body = "please fix this",
        created = os.time(),
        path = "file.txt",
        line = 1,
      }
      local text, hls = {}, {} ---@type string[], table<string, boolean>
      for _, line in ipairs(Render.comment(comment, ctx)) do
        for _, chunk in ipairs(line) do
          if type(chunk[1]) == "string" then
            text[#text + 1] = chunk[1]
            if chunk[1]:find("please fix this", 1, true) and chunk[2] then
              hls[chunk[2]] = true
            end
          end
        end
      end
      return table.concat(text), hls
    end

    it("marks a resolved thread and dims its text", function()
      local text, hls = render(true)
      assert.is_not_nil(text:find("Resolved", 1, true))
      assert.is_true(hls.SnacksGhResolved)
    end)

    it("leaves an open thread as it was", function()
      local text, hls = render(false)
      assert.is_nil(text:find("Resolved", 1, true))
      assert.is_nil(hls.SnacksGhResolved)
    end)
  end)
end)
