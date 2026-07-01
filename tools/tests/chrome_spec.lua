local H = require("tests.harness")
local load = require("lib.load")
local checks = require("lib.checks")
local chrome = require("lib.chrome")

local chromeModel = assert(load.index(require("tests.fixtures.chrome")))
local broken = assert(load.index(require("tests.fixtures.broken")))

-- first finding whose rule matches and whose ids include `id`
local function find(findings, rule, id)
  for _, f in ipairs(findings) do
    if f.rule == rule then
      for _, x in ipairs(f.ids) do if x == id then return f end end
    end
  end
  return nil
end

local F = checks.run(chromeModel)
chrome.classify(F, chromeModel)

H.test("outOfBounds chrome is suppressed with a reason", function(t)
  t.eq(find(F, "outOfBounds", "CHCloseButton").suppressedBy, "namedChromeAtEdge")
  t.eq(find(F, "outOfBounds", "CHTab1").suppressedBy, "namedChromeAtEdge")
  t.eq(find(F, "outOfBounds", "CHTab2").suppressedBy, "namedChromeAtEdge")
  t.eq(find(F, "outOfBounds", "CHBotLeft").suppressedBy, "smallOverflow")
end)

H.test("siblingOverlap chrome is suppressed with the right reason", function(t)
  t.eq(find(F, "siblingOverlap", "CHTab1").suppressedBy, "abuttingTabs")
  t.eq(find(F, "siblingOverlap", "CHStar1").suppressedBy, "containment")
  t.eq(find(F, "siblingOverlap", "CHOkayButtonNormal").suppressedBy, "buttonState")
  t.eq(find(F, "siblingOverlap", "CHRow2Icon").suppressedBy, "textOverTexture")
end)

H.test("the genuine Name-column bug stays real", function(t)
  local ov = find(F, "siblingOverlap", "CHRow1Name")
  t.ok(ov, "expected a Name/Level overlap finding")
  t.falsy(ov.suppressedBy, "Name/Level overlap must NOT be suppressed")
  local tr = find(F, "truncation", "CHRow1Name")
  t.ok(tr, "expected a truncation finding")
  t.falsy(tr.suppressedBy, "truncation must NOT be suppressed")
end)

H.test("suppressed findings record a numeric basis", function(t)
  local f = find(F, "outOfBounds", "CHBotLeft")
  t.ok(f.detail.suppression and f.detail.suppression.basis, "expected a suppression basis string")
  t.contains(f.detail.suppression.basis, "edgeMargin")
end)

H.test("real bugs (broken fixture) are never suppressed as chrome", function(t)
  local B = checks.run(broken)
  chrome.classify(B, broken)
  for _, f in ipairs(B) do
    t.falsy(f.suppressedBy, f.rule .. " on " .. tostring(f.ids[1]) .. " was wrongly suppressed")
  end
end)

-- Tuning (2026-07-01 calibration): parent-name demote + geometry-only sliver.

H.test("outOfBounds chrome is suppressed via a matching PARENT name", function(t)
  -- CHTab3MiddleTexture's own name has no chrome suffix; its parent CHTab3 does.
  local f = find(F, "outOfBounds", "CHTab3MiddleTexture")
  t.ok(f, "expected an outOfBounds finding on the tab-strip texture")
  t.eq(f.suppressedBy, "namedChromeAtEdge")
end)

H.test("a thin sibling sliver overlap is suppressed by geometry alone", function(t)
  -- CHSortA/CHSortB match no chrome name; only the geometric sliver test applies.
  local f = find(F, "siblingOverlap", "CHSortA")
  t.ok(f, "expected a CHSortA/CHSortB overlap finding")
  t.eq(f.suppressedBy, "sliverAbutment")
end)

H.test("classify honors non-default opts (edgeMargin lowers the smallOverflow gate)", function(t)
  local m = assert(load.index(require("tests.fixtures.chrome")))
  local G = checks.run(m)
  chrome.classify(G, m, { edgeMargin = 2 })
  -- CHBotLeft overflows 3px: default edgeMargin=8 => smallOverflow; at 2 it exceeds
  -- the gate and falls through to the name+straddle suppressor instead.
  t.eq(find(G, "outOfBounds", "CHBotLeft").suppressedBy, "namedChromeAtEdge")
end)
