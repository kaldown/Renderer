local H = require("tests.harness")
local svg = require("lib.svg")

-- build a minimal indexed model for rendering
local function model(regions, meta)
  local m = {
    meta = meta or { schema = 1, root = "R", uiParent = { w = 100, h = 100 } },
    regions = regions, byId = {}, childrenOf = {},
  }
  for _, r in ipairs(regions) do m.byId[r.id] = r end
  m.root = m.byId[m.meta.root]
  return m
end

H.test("render emits an svg root with a viewBox", function(t)
  local m = model({ { id = "R", type = "Frame", x = 0, y = 0, w = 100, h = 100, visible = true } })
  local s = svg.render(m, {})
  t.contains(s, "<svg")
  t.contains(s, "viewBox")
end)

H.test("render flips WoW Y-up to SVG Y-down", function(t)
  -- Bottom (WoW y=0) must map LOWER on screen (larger SVG y) than Top (WoW y=90),
  -- regardless of viewport/margin math.
  local m = model({
    { id = "R", type = "Frame", x = 0, y = 0, w = 100, h = 100, visible = true },
    { id = "Bottom", type = "Frame", parent = "R", x = 40, y = 0, w = 10, h = 10, visible = true },
    { id = "Top", type = "Frame", parent = "R", x = 40, y = 90, w = 10, h = 10, visible = true },
  })
  local s = svg.render(m, {})
  local function yOf(id)
    return tonumber(s:match('<rect x="[%-%d%.]+" y="([%-%d%.]+)"[^>]-><title>' .. id .. "</title>"))
  end
  t.ok(yOf("Bottom") and yOf("Top"), "expected both rects rendered")
  t.ok(yOf("Bottom") > yOf("Top"), "WoW-bottom should render at a larger SVG y than WoW-top")
end)

H.test("render viewport includes regions outside the root (no clipping)", function(t)
  -- Escaped sits to the right of the root; its rect must fall within the viewBox.
  local m = model({
    { id = "R", type = "Frame", x = 0, y = 0, w = 100, h = 100, visible = true },
    { id = "Escaped", type = "Frame", parent = "R", x = 120, y = 10, w = 10, h = 10, visible = true },
  })
  local s = svg.render(m, {})
  local vbW = tonumber(s:match('viewBox="0 0 ([%-%d%.]+)'))
  local ex = tonumber(s:match('<rect x="([%-%d%.]+)"[^>]-><title>Escaped'))
  t.ok(ex + 10 <= vbW, "Escaped's right edge must be within the viewBox width")
end)

H.test("render marks colliding regions red", function(t)
  local m = model({
    { id = "R", type = "Frame", x = 0, y = 0, w = 100, h = 100, visible = true },
    { id = "C", type = "Frame", parent = "R", x = 10, y = 10, w = 10, h = 10, visible = true },
  })
  local findings = { { rule = "siblingOverlap", severity = "high", ids = { "C" }, message = "x" } }
  local s = svg.render(m, findings)
  t.contains(s, "#ff4040")
end)

H.test("render escapes XML metacharacters in text", function(t)
  local m = model({
    { id = "R", type = "Frame", x = 0, y = 0, w = 100, h = 100, visible = true },
    { id = "T", type = "FontString", parent = "R", x = 0, y = 0, w = 50, h = 10, visible = true, text = "a & b < c" },
  })
  local s = svg.render(m, {})
  t.contains(s, "a &amp; b &lt; c")
  t.absent(s, "b < c")
end)

H.test("render draws suppressed collisions muted, not red", function(t)
  local m = model({
    { id = "R", type = "Frame", x = 0, y = 0, w = 100, h = 100, visible = true },
    { id = "Chrome", type = "Frame", parent = "R", x = 10, y = 10, w = 10, h = 10, visible = true },
  })
  local findings = {
    { rule = "siblingOverlap", severity = "high", ids = { "Chrome" }, message = "x",
      suppressedBy = "containment" },
  }
  local s = svg.render(m, findings)
  t.contains(s, "#c8a24a")   -- muted color present
  t.absent(s, "#ff4040")     -- the suppressed id is NOT drawn red
end)

H.test("a region in both a real and a suppressed collision is drawn red (real wins)", function(t)
  local m = model({
    { id = "R", type = "Frame", x = 0, y = 0, w = 100, h = 100, visible = true },
    { id = "Both", type = "Frame", parent = "R", x = 10, y = 10, w = 10, h = 10, visible = true },
  })
  local findings = {
    { rule = "siblingOverlap", severity = "high", ids = { "Both" }, message = "real" },
    { rule = "siblingOverlap", severity = "high", ids = { "Both" }, message = "chrome",
      suppressedBy = "containment" },
  }
  local s = svg.render(m, findings)
  t.contains(s, "#ff4040")   -- real collision wins: drawn red
  t.absent(s, "#c8a24a")     -- never muted when also named by a real finding
end)

H.test("texture tooltips carry the fileID", function(t)
  local m = model({
    { id = "R", type = "Frame", x = 0, y = 0, w = 100, h = 100, visible = true },
    { id = "T1", type = "Texture", parent = "R", x = 0, y = 0, w = 60, h = 60, visible = true,
      drawLayer = "ARTWORK", texture = 130688 },
  })
  local s = svg.render(m, {})
  t.contains(s, "T1 tex=130688")
end)
