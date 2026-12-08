describe("gh.diff_hunks", function()
  local Actions = require("snacks.gh.actions")
  local pick = Snacks.picker.pick

  ---@type {source: string, opts: snacks.picker.Config}[]
  local opened

  before_each(function()
    opened = {}
    ---@diagnostic disable-next-line: duplicate-set-field
    Snacks.picker.pick = function(source, opts)
      opened[#opened + 1] = { source = source, opts = opts }
    end
  end)

  after_each(function()
    Snacks.picker.pick = pick
  end)

  local pr = { repo = "owner/repo", number = 7, type = "pr" }

  it("opens gh_diff with one item per hunk", function()
    Actions.actions.gh_diff_hunks.action(pr, {})
    assert.equals(1, #opened)
    assert.equals("gh_diff", opened[1].source)
    assert.equals(false, opened[1].opts.group)
    assert.equals(7, opened[1].opts.pr)
    assert.equals("owner/repo", opened[1].opts.repo)
  end)

  it("keeps the default PR diff grouped by file", function()
    Actions.actions.gh_diff.action(pr, {})
    assert.equals(1, #opened)
    assert.equals("gh_diff", opened[1].source)
    assert.is_nil(opened[1].opts.group)
  end)

  it("does nothing without an item", function()
    Actions.actions.gh_diff_hunks.action(nil, {})
    assert.equals(0, #opened)
  end)

  it("is listed in the PR actions next to the PR diff", function()
    local actions = Actions.get_actions(pr, {})
    assert.is_not_nil(actions.gh_diff)
    assert.is_not_nil(actions.gh_diff_hunks)
    assert.equals("View diff for PR #7 (hunks)", actions.gh_diff_hunks.desc)
  end)

  it("is not listed for issues", function()
    local actions = Actions.get_actions({ repo = "owner/repo", number = 7, type = "issue" }, {})
    assert.is_nil(actions.gh_diff_hunks)
  end)
end)
