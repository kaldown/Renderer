-- Test runner. Invoke from anywhere:  lua5.1 tools/tests/run.lua
-- Bootstraps package.path relative to this script so `require("lib.x")`,
-- `require("tests.harness")` and `require("tests.fixtures.x")` all resolve,
-- then auto-discovers and requires every tools/tests/*_spec.lua and runs them.

local here = arg[0]:gsub("[^/\\]*$", "")          -- e.g. "tools/tests/"
local toolsDir = here .. "../"                      -- "tools/tests/../" -> tools/
package.path = table.concat({
  toolsDir .. "?.lua",
  toolsDir .. "?/init.lua",
  package.path,
}, ";")

local H = require("tests.harness")

local pipe = io.popen and io.popen("ls " .. here .. "*_spec.lua 2>/dev/null")
if not pipe then
  io.stderr:write("cannot list spec files (io.popen unavailable)\n")
  os.exit(1)
end
local any = false
for line in pipe:lines() do
  local base = line:match("([^/\\]+)%.lua$")
  if base then
    any = true
    local ok, err = pcall(require, "tests." .. base)
    if not ok then
      H.test("load spec " .. base, function() error(err, 0) end)
    end
  end
end
pipe:close()

if not any then
  print("0 passed, 0 failed, 0 total  (no *_spec.lua yet)")
  os.exit(0)
end

os.exit(H.run() > 0 and 1 or 0)
