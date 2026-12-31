---@module "luassert"

local Item = require("snacks.gh.item")

describe("GitHub repository URLs", function()
  it("keeps the Enterprise hostname for CLI and API requests", function()
    local repo = Item.get_repo("https://github.example.com/acme/widgets/pull/42")
    assert.are.equal("github.example.com/acme/widgets", repo)

    local path, hostname = Item.split_repo(assert(repo))
    assert.are.equal("acme/widgets", path)
    assert.are.equal("github.example.com", hostname)
  end)

  it("preserves the unqualified repository for github.com", function()
    local repo = Item.get_repo("https://github.com/acme/widgets/issues/42")
    assert.are.equal("acme/widgets", repo)

    local path, hostname = Item.split_repo(assert(repo))
    assert.are.equal("acme/widgets", path)
    assert.is_nil(hostname)
  end)
end)
