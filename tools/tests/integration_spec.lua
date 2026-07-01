local H = require("tests.harness")
local render = require("render")

local DUMP = [[
return { meta = { schema = 1, root = "R", uiParent = { w = 100, h = 100 } },
  regions = {
    { id = "R", type = "Frame", x = 0, y = 0, w = 100, h = 100, shown = true, visible = true, clipsChildren = true },
    { id = "A", type = "Frame", parent = "R", x = 10, y = 10, w = 20, h = 20, shown = true, visible = true, level = 1 },
    { id = "B", type = "Frame", parent = "R", x = 20, y = 10, w = 20, h = 20, shown = true, visible = true, level = 1 },
  } }
]]

H.test("process turns a dump with an overlap into svg + report + findings", function(t)
  local res, err = render.process(DUMP)
  t.ok(res, "expected a result, got error: " .. tostring(err))
  t.ok(#res.findings > 0, "expected at least one finding")
  t.contains(res.svg, "<svg")
  t.contains(res.report, "siblingOverlap")
end)

H.test("process surfaces a dump error", function(t)
  local res, err = render.process("return 5")
  t.falsy(res)
  t.contains(err, "table")
end)

-- The fixture file IS a `return {…}` chunk, so its raw text feeds process() directly.
-- The runner is invoked from the repo root, so this relative path resolves.
H.test("process classifies chrome so the default report hides it", function(t)
  local f = assert(io.open("tools/tests/fixtures/chrome.lua", "r"))
  local text = f:read("*a"); f:close()
  local res = assert(render.process(text))
  t.contains(res.report, "CHRow1Name")            -- real bug shown
  t.contains(res.report, "suppressed as chrome")  -- chrome hidden by default
  t.absent(res.report, "CHCloseButton")           -- chrome id absent by default
  local resAll = assert(render.process(text, { all = true }))
  t.contains(resAll.report, "CHCloseButton")      -- revealed with --all
end)
