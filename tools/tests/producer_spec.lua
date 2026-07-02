-- Headless simulation of the ADDON against mock WoW frames (see tests/wow_mock.lua).
-- Drives /uidump on a synthetic frame tree, then feeds the produced dump through
-- the CONSUMER. Validates the id scheme, cycle guard, rect normalization, and
-- record building without a game client. Run from the repo root.
-- Consumer copies of tools/ don't carry addon/ - skip the addon-simulation specs there.
do
  local f = io.open("addon/Serialize.lua", "r")
  if not f then print("SKIP  " .. (... or "spec") .. " (no addon/ beside tools/ - consumer copy)") return end
  f:close()
end
local H = require("tests.harness")
local mock = require("tests.wow_mock")
local load = require("lib.load")
local checks = require("lib.checks")

local mockObj = mock.mockObj

-- A synthetic tree exercising every id path + a planted sibling overlap + a cycle.
local function buildTree()
  local tex1 = mockObj({ type = "Texture", rect = { 10, 10, 5, 5 }, props = { drawLayer = "ARTWORK" } }) -- anon, no key
  local fsHeader = mockObj({ type = "FontString", rect = { 5, 80, 40, 10 },
    props = { text = "Hi", stringWidth = 8, truncated = false, drawLayer = "OVERLAY" } })                -- anon, no key
  local header = mockObj({ type = "Frame", parentKey = "Header", rect = { 5, 70, 40, 25 },
    props = { level = 2 }, regions = { fsHeader } })                                                     -- anon, parentKey
  local named = mockObj({ type = "Frame", name = "MockChildNamed", rect = { 50, 10, 20, 20 }, props = { level = 2 } })
  local overlapA = mockObj({ type = "Frame", name = "OverlapA", rect = { 60, 10, 20, 20 }, props = { level = 3 } })
  local overlapB = mockObj({ type = "Frame", name = "OverlapB", rect = { 70, 10, 20, 20 }, props = { level = 3 } })
  local anonFrame = mockObj({ type = "Frame", rect = { 0, 0, 5, 5 }, props = { level = 2 } })            -- anon, no key
  local root = mockObj({ type = "Frame", name = "MockRoot", rect = { 0, 0, 100, 100 },
    props = { level = 1, clipsChildren = true },
    regions = { tex1 }, children = { header, named, overlapA, overlapB, anonFrame } })
  anonFrame._children = { root } -- cycle: must be skipped by the visited-set, not loop forever
  return root
end

H.test("addon traversal produces a consumer-valid dump with hybrid ids", function(t)
  local env = mock.loadAddon()
  env.MockRoot = buildTree() -- reachable via _G["MockRoot"]
  env.SlashCmdList["UIDUMP"]("MockRoot")

  local dumpTable = assert(env.RendererDB and env.RendererDB.lastDump, "addon did not store a dump")
  local model, err = load.index(dumpTable)
  t.ok(model, "consumer failed to load addon output: " .. tostring(err))

  for _, id in ipairs({
    "MockRoot", "MockRoot.Texture#1", "MockRoot.Header", "MockRoot.Header.FontString#1",
    "MockChildNamed", "OverlapA", "OverlapB", "MockRoot.Frame#1",
  }) do
    t.ok(model.byId[id], "expected id in dump: " .. id)
  end
end)

H.test("addon dump normalizes geometry and is analyzable by the checker", function(t)
  local env = mock.loadAddon()
  env.MockRoot = buildTree()
  env.SlashCmdList["UIDUMP"]("MockRoot")
  local model = assert(load.index(env.RendererDB.lastDump))

  -- scale ratio is 1 here, so coords pass through unchanged
  t.near(model.byId["MockRoot"].w, 100, 1e-9)
  t.eq(model.byId["MockRoot"].clipsChildren, true)
  t.eq(model.byId["MockRoot.Header"].parentKey, "Header")

  -- the planted OverlapA/OverlapB collision is detectable end-to-end
  local findings = checks.run(model)
  local hit = false
  for _, f in ipairs(findings) do
    if f.rule == "siblingOverlap" then
      local a, b = f.ids[1], f.ids[2]
      if (a == "OverlapA" and b == "OverlapB") or (a == "OverlapB" and b == "OverlapA") then hit = true end
    end
  end
  t.ok(hit, "expected the planted OverlapA/OverlapB overlap to be reported")
end)

H.test("texture records carry texCoord/drawSubLevel/blendMode/atlasInfo when set", function(t)
  local env = mock.loadAddon()
  local tex = mockObj({ type = "Texture", name = "ArtTex", rect = { 0, 0, 10, 10 }, props = {
    drawLayer = "ARTWORK", drawSubLevel = 2, blendMode = "ADD", texture = 130688,
    texCoord = { 0.25, 0, 0.25, 1, 0.75, 0, 0.75, 1 },   -- axis-aligned crop l=.25 r=.75 t=0 b=1
    atlas = "mock-atlas",
  } })
  env.MockRoot = mockObj({ type = "Frame", name = "MockRoot", rect = { 0, 0, 100, 100 },
    props = { level = 1 }, regions = { tex } })
  env.SlashCmdList["UIDUMP"]("MockRoot")
  local rec
  for _, r in ipairs(env.RendererDB.lastDump.regions) do if r.id == "ArtTex" then rec = r end end
  t.ok(rec, "ArtTex record missing")
  t.eq(rec.drawSubLevel, 2)
  t.eq(rec.blendMode, "ADD")
  t.ok(rec.texCoord, "texCoord missing")
  t.near(rec.texCoord.l, 0.25); t.near(rec.texCoord.r, 0.75)
  t.near(rec.texCoord.t, 0);    t.near(rec.texCoord.b, 1)
  t.ok(rec.atlasInfo, "atlasInfo missing")
  t.eq(rec.atlasInfo.file, 131139)
  t.near(rec.atlasInfo.l, 0.1)
end)

H.test("identity texCoord and missing APIs yield ABSENT fields, never wrong ones", function(t)
  local env = mock.loadAddon()
  local plain = mockObj({ type = "Texture", name = "PlainTex", rect = { 0, 0, 10, 10 },
    props = { drawLayer = "ARTWORK", texture = 42 } })
  plain.GetBlendMode = nil                        -- API missing on this client
  env.MockRoot = mockObj({ type = "Frame", name = "MockRoot", rect = { 0, 0, 100, 100 },
    props = { level = 1 }, regions = { plain } })
  env.SlashCmdList["UIDUMP"]("MockRoot")
  local rec
  for _, r in ipairs(env.RendererDB.lastDump.regions) do if r.id == "PlainTex" then rec = r end end
  t.ok(rec, "PlainTex record missing")
  t.eq(rec.texCoord, nil, "identity texCoord must be omitted")
  t.eq(rec.blendMode, nil)
  t.eq(rec.atlasInfo, nil)
end)
