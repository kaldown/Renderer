local H = require("tests.harness")
local load = require("lib.load")
local checks = require("lib.checks")

local broken = assert(load.index(require("tests.fixtures.broken")))
local clean = assert(load.index(require("tests.fixtures.clean")))

-- true if some finding with `rule` names `id` among its ids
local function fires(findings, rule, id)
  for _, f in ipairs(findings) do
    if f.rule == rule then
      for _, x in ipairs(f.ids) do
        if x == id then return true end
      end
    end
  end
  return false
end

local BROKEN = checks.run(broken)

H.test("siblingOverlap flags the overlapping pair", function(t)
  t.ok(fires(BROKEN, "siblingOverlap", "Panel.A"), "expected Panel.A in a siblingOverlap finding")
  t.ok(fires(BROKEN, "siblingOverlap", "Panel.B"), "expected Panel.B in a siblingOverlap finding")
end)

H.test("childOverflow flags a child past its inner clipping panel", function(t)
  t.ok(fires(BROKEN, "childOverflow", "Panel.Clip.Spill"), "expected Spill flagged")
  t.ok(fires(BROKEN, "childOverflow", "Panel.Clip"), "expected the clipping panel named")
end)

H.test("outOfBounds flags a region escaping the root", function(t)
  t.ok(fires(BROKEN, "outOfBounds", "Panel.Escaped"))
end)

H.test("truncation flags truncated text", function(t)
  t.ok(fires(BROKEN, "truncation", "Panel.Label"))
end)

H.test("zeroSize flags a visible zero-width region", function(t)
  t.ok(fires(BROKEN, "zeroSize", "Panel.Ghost"))
end)

H.test("offscreen flags a region off the screen", function(t)
  t.ok(fires(BROKEN, "offscreen", "Panel.Gone"))
end)

H.test("childOverflow does NOT fire for a region that merely escapes the root", function(t)
  -- Panel.Escaped leaves the root but the root is its only clipping ancestor,
  -- which childOverflow excludes (that's outOfBounds' job).
  t.falsy(fires(BROKEN, "childOverflow", "Panel.Escaped"))
end)

H.test("clean dump yields no findings", function(t)
  t.eq(#checks.run(clean), 0)
end)

H.test("findings carry structured detail (parts + metrics)", function(t)
  local oob
  for _, f in ipairs(BROKEN) do if f.rule == "outOfBounds" then oob = f; break end end
  t.ok(oob and oob.detail, "expected detail on the outOfBounds finding")
  t.ok(oob.detail.parts and #oob.detail.parts == 1, "expected exactly one part")
  t.eq(oob.detail.parts[1].id, "Panel.Escaped")
  t.ok(type(oob.detail.metrics.maxOverflow) == "number", "expected a maxOverflow number")
  t.ok(oob.detail.metrics.straddles ~= nil, "expected a straddles flag")
end)

H.test("siblingOverlap detail includes intersect + containment", function(t)
  local ov
  for _, f in ipairs(BROKEN) do if f.rule == "siblingOverlap" then ov = f; break end end
  t.ok(ov and ov.detail and ov.detail.metrics, "expected metrics on siblingOverlap")
  t.ok(ov.detail.metrics.intersect ~= nil, "expected an intersect rect")
  t.eq(ov.detail.metrics.containment, nil) -- Panel.A / Panel.B do not contain each other
end)
