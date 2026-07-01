-- Minimal dependency-free test harness (Lua 5.1).
-- Usage in a *_spec.lua:
--   local H = require("tests.harness")
--   H.test("name", function(t) t.eq(a, b) end)
-- The runner (run.lua) requires all specs, then calls H.run().

local H = { _tests = {} }

function H.test(name, fn)
  H._tests[#H._tests + 1] = { name = name, fn = fn }
end

local function fmt(v)
  if type(v) == "string" then return string.format("%q", v) end
  return tostring(v)
end

local function make_t()
  local t = {}
  function t.ok(cond, msg)
    if not cond then error(msg or "expected a truthy value", 2) end
  end
  function t.falsy(cond, msg)
    if cond then error(msg or "expected a falsy value", 2) end
  end
  function t.eq(a, b, msg)
    if a ~= b then error((msg or "values differ") .. ": " .. fmt(a) .. " ~= " .. fmt(b), 2) end
  end
  function t.near(a, b, eps, msg)
    eps = eps or 1e-9
    if type(a) ~= "number" or type(b) ~= "number" or math.abs(a - b) > eps then
      error((msg or "not near") .. ": " .. fmt(a) .. " vs " .. fmt(b) .. " (eps " .. tostring(eps) .. ")", 2)
    end
  end
  function t.contains(s, sub, msg)
    if type(s) ~= "string" or not s:find(sub, 1, true) then
      error((msg or "substring not found") .. ": " .. fmt(sub) .. " in " .. fmt(s), 2)
    end
  end
  function t.absent(s, sub, msg)
    if type(s) == "string" and s:find(sub, 1, true) then
      error((msg or "substring unexpectedly found") .. ": " .. fmt(sub), 2)
    end
  end
  return t
end

function H.run()
  local pass, fail = 0, 0
  for _, tc in ipairs(H._tests) do
    local ok, err = pcall(tc.fn, make_t())
    if ok then
      pass = pass + 1
      print("PASS  " .. tc.name)
    else
      fail = fail + 1
      print("FAIL  " .. tc.name .. "\n      " .. tostring(err))
    end
  end
  print(string.format("\n%d passed, %d failed, %d total", pass, fail, pass + fail))
  return fail
end

return H
