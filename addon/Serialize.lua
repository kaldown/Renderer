-- Renderer serializer — deterministic, loadstring-able Lua-literal output.
-- Pure Lua (no WoW APIs) so it is unit-testable outside the client. Shared with
-- the rest of the addon via the addon namespace table (`...`'s 2nd return).

local _, ns = ...
ns = ns or {}

local serializeValue, keyStr

function keyStr(k)
  if type(k) == "string" and k:match("^[%a_][%w_]*$") then
    return k
  end
  return "[" .. serializeValue(k) .. "]"
end

function serializeValue(v)
  local tv = type(v)
  if tv == "nil" then
    return "nil"
  elseif tv == "boolean" then
    return v and "true" or "false"
  elseif tv == "number" then
    if v ~= v or v == math.huge or v == -math.huge then return "nil" end -- non-finite -> absent
    return string.format("%.14g", v)
  elseif tv == "string" then
    return string.format("%q", v)
  elseif tv == "table" then
    local parts, n = {}, #v
    for i = 1, n do parts[#parts + 1] = serializeValue(v[i]) end
    local keys = {}
    for k in pairs(v) do
      if not (type(k) == "number" and k >= 1 and k <= n and k == math.floor(k)) then
        keys[#keys + 1] = k
      end
    end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    for _, k in ipairs(keys) do
      parts[#parts + 1] = keyStr(k) .. "=" .. serializeValue(v[k])
    end
    return "{" .. table.concat(parts, ",") .. "}"
  end
  return "nil" -- functions / userdata are skipped
end

-- Assemble a full dump with one region record per line (readable + greppable).
function ns.serializeDump(dump)
  local lines = { "{", "  meta = " .. serializeValue(dump.meta) .. ",", "  regions = {" }
  for _, rec in ipairs(dump.regions) do
    lines[#lines + 1] = "    " .. serializeValue(rec) .. ","
  end
  lines[#lines + 1] = "  },"
  lines[#lines + 1] = "}"
  return table.concat(lines, "\n")
end

ns.serializeValue = serializeValue

return ns
