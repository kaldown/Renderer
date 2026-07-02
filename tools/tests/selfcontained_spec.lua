-- Guards the delivery contract: a copy of tools/ must be self-documenting.
-- Runs from the repo root (like every spec); paths are relative to it.
local H = require("tests.harness")

local function exists(path)
  local f = io.open(path, "r")
  if f then f:close(); return true end
  return false
end

H.test("tools/ carries the canonical manual (PROTOCOL.md)", function(t)
  t.ok(exists("tools/PROTOCOL.md"), "tools/PROTOCOL.md missing - manual must travel with the tool")
end)

H.test("tools/ has a README front door pointing at the manual", function(t)
  t.ok(exists("tools/README.md"), "tools/README.md missing")
  local f = assert(io.open("tools/README.md", "r"))
  local s = f:read("*a"); f:close()
  t.contains(s, "PROTOCOL.md")
end)

H.test("the manual opens with the consumer quickstart", function(t)
  local f = assert(io.open("tools/PROTOCOL.md", "r"))
  local s = f:read("*a"); f:close()
  t.contains(s, "Quickstart")
  t.contains(s, "What dumps cannot prove")
  t.contains(s, "Transposing the dump")
end)
