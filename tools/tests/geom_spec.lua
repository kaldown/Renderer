local H = require("tests.harness")
local geom = require("lib.geom")

local function r(x, y, w, h) return { x = x, y = y, w = w, h = h } end

H.test("intersects: touching edges do not intersect", function(t)
  t.falsy(geom.intersects(r(0, 0, 10, 10), r(10, 0, 10, 10), 0))
end)

H.test("intersects: overlap detected and area computed", function(t)
  t.ok(geom.intersects(r(0, 0, 10, 10), r(5, 0, 10, 10), 0))
  t.eq(geom.intersectionArea(r(0, 0, 10, 10), r(5, 0, 10, 10)), 50)
end)

H.test("intersectionArea is zero for disjoint rects", function(t)
  t.eq(geom.intersectionArea(r(0, 0, 10, 10), r(20, 20, 5, 5)), 0)
end)

H.test("contains: inner fully inside, and not", function(t)
  t.ok(geom.contains(r(0, 0, 10, 10), r(1, 1, 8, 8), 0))
  t.falsy(geom.contains(r(0, 0, 10, 10), r(-1, 0, 5, 5), 0))
end)

H.test("overflow: reports the offending side amount", function(t)
  local o = geom.overflow(r(0, 0, 10, 10), r(-1, 1, 3, 3), 0.5)
  t.eq(o.left, 1)
  t.eq(o.right, 0)
  t.eq(o.bottom, 0)
  t.eq(o.top, 0)
  t.ok(geom.anyOverflow(r(0, 0, 10, 10), r(-1, 1, 3, 3), 0.5))
  t.falsy(geom.anyOverflow(r(0, 0, 10, 10), r(1, 1, 3, 3), 0.5))
end)

H.test("isEmpty: zero dimension is empty", function(t)
  t.ok(geom.isEmpty(r(0, 0, 0, 5), 0))
  t.falsy(geom.isEmpty(r(0, 0, 5, 5), 0.5))
end)

H.test("offscreen: fully left of the screen", function(t)
  local screen = { w = 100, h = 100 }
  t.ok(geom.offscreen(r(-20, 0, 10, 10), screen))
  t.falsy(geom.offscreen(r(50, 50, 10, 10), screen))
end)

H.test("offscreen: fully right/above the screen", function(t)
  local screen = { w = 100, h = 100 }
  t.ok(geom.offscreen(r(120, 0, 10, 10), screen))
  t.ok(geom.offscreen(r(0, 120, 10, 10), screen))
end)

H.test("offscreen: a zero-size rect sitting on-screen is NOT off-screen", function(t)
  t.falsy(geom.offscreen(r(50, 50, 0, 10), { w = 100, h = 100 }))
end)
