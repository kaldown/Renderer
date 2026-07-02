-- Headless tests for the /uidump popup menu logic (candidate discovery, the menu
-- model, and click-equals-command equivalence). The UI itself (CreateFrame) is
-- stubbed by tests/wow_mock.lua; we test the pure logic the addon exposes on ns.
-- Consumer copies of tools/ don't carry addon/ - skip the addon-simulation specs there.
do
  local f = io.open("addon/Serialize.lua", "r")
  if not f then print("SKIP  " .. (... or "spec") .. " (no addon/ beside tools/ - consumer copy)") return end
  f:close()
end
local H = require("tests.harness")
local mock = require("tests.wow_mock")

local function uiParentWith(children)
  return mock.mockObj({ type = "Frame", name = "UIParent", rect = { 0, 0, 500, 500 }, children = children })
end

H.test("collectCandidates returns visible named top-level frames, sorted", function(t)
  local env, ns = mock.loadAddon()
  env.UIParent = uiParentWith({
    mock.mockObj({ type = "Frame", name = "ZFrame", rect = { 0, 0, 10, 10 } }),
    mock.mockObj({ type = "Frame", name = "AFrame", rect = { 0, 0, 10, 10 } }),
    mock.mockObj({ type = "Frame", name = "HiddenFrame", rect = { 0, 0, 10, 10 }, shown = false }),
    mock.mockObj({ type = "Frame", name = "RendererMenuFrame", rect = { 0, 0, 10, 10 } }), -- our own frame
    mock.mockObj({ type = "Frame", rect = { 0, 0, 10, 10 } }),                             -- unnamed
  })
  local names = ns.collectCandidates()
  t.eq(#names, 2, "only the two visible, named, non-Renderer frames qualify")
  t.eq(names[1], "AFrame")
  t.eq(names[2], "ZFrame")
end)

H.test("buildMenuModel lists UIParent-everything first, then candidates", function(t)
  local env, ns = mock.loadAddon()
  env.UIParent = uiParentWith({ mock.mockObj({ type = "Frame", name = "BFrame", rect = { 0, 0, 10, 10 } }) })
  local rows = ns.buildMenuModel()
  t.eq(rows[1].name, "UIParent")
  t.contains(rows[1].label, "everything")
  t.eq(rows[2].name, "BFrame")
  t.eq(rows[2].label, "BFrame")
end)

H.test("dumpFrame(name) dumps that frame - identical to typing /uidump <name>", function(t)
  local env, ns = mock.loadAddon()
  env.MockRoot = mock.mockObj({ type = "Frame", name = "MockRoot", rect = { 0, 0, 100, 100 }, props = { level = 1 } })

  ns.dumpFrame("MockRoot")
  local viaMenu = assert(env.RendererDB and env.RendererDB.lastDump, "dumpFrame did not store a dump")
  t.eq(viaMenu.meta.root, "MockRoot")

  env.RendererDB = nil
  env.SlashCmdList["UIDUMP"]("MockRoot")
  local viaSlash = assert(env.RendererDB and env.RendererDB.lastDump, "slash path did not store a dump")
  t.eq(viaSlash.meta.root, "MockRoot")
end)

H.test("bare /uidump opens the menu without dumping or erroring", function(t)
  local env = mock.loadAddon()
  env.UIParent = uiParentWith({ mock.mockObj({ type = "Frame", name = "CFrame", rect = { 0, 0, 10, 10 } }) })
  env.SlashCmdList["UIDUMP"]("") -- must not error under the CreateFrame stub
  t.falsy(env.RendererDB and env.RendererDB.lastDump, "bare /uidump must not itself produce a dump")
end)
