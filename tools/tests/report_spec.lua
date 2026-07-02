local H = require("tests.harness")
local report = require("lib.report")
local load = require("lib.load")
local checks = require("lib.checks")
local chrome = require("lib.chrome")

local function classified()
  local m = assert(load.index(require("tests.fixtures.chrome")))
  local f = checks.run(m)
  chrome.classify(f, m)
  return f, m
end

H.test("format renders a finding with severity, rule and ids", function(t)
  local model = { regions = { {}, {}, {} } }
  local findings = { { rule = "siblingOverlap", severity = "high", ids = { "A", "B" }, message = "A overlaps B" } }
  local s = report.format(findings, model)
  t.contains(s, "HIGH")
  t.contains(s, "siblingOverlap")
  t.contains(s, "A overlaps B")
  t.contains(s, "ids: A, B")
end)

H.test("format reports a clean model with a region count", function(t)
  local s = report.format({}, { regions = { {}, {} } })
  t.contains(s, "No layout issues")
  t.contains(s, "2 regions")
end)

H.test("default report shows real findings and hides chrome behind a count", function(t)
  local f, m = classified()
  local s = report.format(f, m) -- no opts => default
  t.contains(s, "CHRow1Name")             -- the real bug is shown
  t.contains(s, "suppressed as chrome")   -- chrome summarized, not listed
  t.absent(s, "CHCloseButton")            -- a chrome id is NOT in the default report
end)

H.test("--all reveals suppressed chrome with its reason", function(t)
  local f, m = classified()
  local s = report.format(f, m, { all = true })
  t.contains(s, "CHCloseButton")
  t.contains(s, "[chrome: namedChromeAtEdge]")
  t.contains(s, "[REAL]")
end)

H.test("a real finding block includes parts and a metrics line", function(t)
  local f, m = classified()
  local s = report.format(f, m)
  t.contains(s, "CHRow1Level")   -- the other part of the overlap block
  t.contains(s, "overlap=")      -- siblingOverlap metrics line
end)

H.test("report always ends with the guide footer", function(t)
  local clean = report.format({}, { regions = { {} } })
  t.contains(clean, "Guide: PROTOCOL.md")
  local f, m = classified()
  t.contains(report.format(f, m), "Guide: PROTOCOL.md")
end)

H.test("finding parts print texture fileID and atlas when present", function(t)
  local dump = { meta = { schema = 1, root = "R" }, regions = {
    { id = "R", type = "Frame", x = 0, y = 0, w = 100, h = 100, shown = true, visible = true, level = 1 },
    { id = "T1", type = "Texture", parent = "R", x = 0, y = 0, w = 60, h = 60, shown = true, visible = true,
      drawLayer = "ARTWORK", texture = 130688 },
    { id = "T2", type = "Texture", parent = "R", x = 30, y = 30, w = 60, h = 60, shown = true, visible = true,
      drawLayer = "ARTWORK", texture = "Interface\\AddOns\\X\\art", atlas = "some-atlas" },
  } }
  local m = assert(load.index(dump))
  local f = checks.run(m)
  local s = report.format(f, m, { all = true })
  t.contains(s, "tex=130688")
  t.contains(s, "atlas=some-atlas")
end)

H.test("known painted-chrome art triggers the report warning block", function(t)
  local dump = { meta = { schema = 1, root = "R" }, regions = {
    { id = "R", type = "Frame", x = 0, y = 0, w = 100, h = 100, shown = true, visible = true },
    { id = "TopLeft", type = "Texture", parent = "R", x = 0, y = 0, w = 60, h = 60, shown = true, visible = true,
      drawLayer = "ARTWORK", texture = 130688 },
  } }
  local m = assert(load.index(dump))
  local s = report.format({}, m)
  t.contains(s, "WARNING: painted-chrome art present")
  t.contains(s, "TopLeft")
  t.contains(s, "130688")
  t.contains(s, "What dumps cannot prove")
end)

H.test("no warning block without known painted-chrome art", function(t)
  local dump = { meta = { schema = 1, root = "R" }, regions = {
    { id = "R", type = "Frame", x = 0, y = 0, w = 100, h = 100, shown = true, visible = true },
    { id = "T", type = "Texture", parent = "R", x = 0, y = 0, w = 60, h = 60, shown = true, visible = true,
      drawLayer = "ARTWORK", texture = 999999 },
  } }
  local m = assert(load.index(dump))
  t.absent(report.format({}, m), "WARNING: painted-chrome")
end)

H.test("hidden regions do not trigger the painted-chrome warning", function(t)
  local dump = { meta = { schema = 1, root = "R" }, regions = {
    { id = "R", type = "Frame", x = 0, y = 0, w = 100, h = 100, shown = true, visible = true },
    { id = "TopLeft", type = "Texture", parent = "R", x = 0, y = 0, w = 60, h = 60, shown = false, visible = false,
      drawLayer = "ARTWORK", texture = 130688 },
  } }
  local m = assert(load.index(dump))
  t.absent(report.format({}, m), "WARNING: painted-chrome")
end)
