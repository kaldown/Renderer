-- Proves the ADDON's serializer (addon/Serialize.lua, pure Lua) produces output
-- the CONSUMER can load — i.e. producer/consumer schema compatibility, verified
-- without a WoW client. Run from the repo root.
-- Consumer copies of tools/ don't carry addon/ - skip the addon-simulation specs there.
do
  local f = io.open("addon/Serialize.lua", "r")
  if not f then print("SKIP  " .. (... or "spec") .. " (no addon/ beside tools/ - consumer copy)") return end
  f:close()
end
local H = require("tests.harness")
local load = require("lib.load")

local ns = {}
local chunk = assert(loadfile("addon/Serialize.lua"), "addon/Serialize.lua not found (run from repo root)")
chunk("Renderer", ns) -- WoW passes (addonName, addonTable); we fake it
local serializeDump = assert(ns.serializeDump, "Serialize.lua must define ns.serializeDump")

H.test("addon serializer output round-trips through the consumer loader", function(t)
  local dump = {
    meta = {
      schema = 1, root = "R",
      uiParent = { w = 100, h = 100 },
      build = { version = "1.15.7", interface = 11507 },
    },
    regions = {
      { id = "R", type = "Frame", x = 0.5, y = 1.25, w = 10, h = 20,
        shown = true, visible = true, clipsChildren = true },
      { id = "R.Label", type = "FontString", parent = "R", parentKey = "Label",
        x = 1, y = 2, w = 8, h = 4, shown = true, visible = true,
        text = 'He said "hi"\nbye', truncated = false,
        font = { path = "Fonts\\X.TTF", size = 12, flags = "" } },
      { id = "R.Tex", type = "Texture", parent = "R", x = 0, y = 0, w = 5, h = 5,
        shown = true, visible = true, vertexColor = { r = 1, g = 0.5, b = 0, a = 1 } },
    },
  }
  local text = "return " .. serializeDump(dump)
  local model, err = load.parse(text)
  t.ok(model, "round-trip parse failed: " .. tostring(err))
  t.eq(model.meta.root, "R")
  t.eq(model.byId["R"].clipsChildren, true)
  t.near(model.byId["R"].y, 1.25, 1e-9)
  t.eq(model.byId["R.Label"].text, 'He said "hi"\nbye') -- quotes + newline survive
  t.eq(model.byId["R.Label"].font.size, 12)
  t.near(model.byId["R.Tex"].vertexColor.g, 0.5, 1e-9)
  t.eq(#model.childrenOf["R"], 2)
end)

H.test("addon serializer emits one line per region (readable/greppable)", function(t)
  local dump = { meta = { schema = 1, root = "R" }, regions = {
    { id = "R", type = "Frame", x = 0, y = 0, w = 1, h = 1, shown = true, visible = true },
    { id = "R.A", type = "Frame", parent = "R", x = 0, y = 0, w = 1, h = 1, shown = true, visible = true },
  } }
  local _, newlines = serializeDump(dump):gsub("\n", "")
  t.ok(newlines >= 3, "expected multiple lines, one per region")
end)
