-- Dump loader: turn dump text (a `return {…}` chunk, or a `RendererDB = {…}`
-- SavedVariables assignment) into an indexed model the checker/renderer use.
--
--   model = {
--     meta       = <table>,               -- dump header
--     regions    = <array of records>,
--     byId       = { [id] = record },
--     childrenOf = { [parentId] = { record, ... } },
--     root       = byId[meta.root],
--   }

local M = {}

local SCHEMA = 1

-- Load a dump chunk. By design the dump IS a native Lua table, so we execute it
-- with loadstring rather than writing a parser (see docs/design.md "zero parsing").
--
-- SECURITY: this runs Lua from a dump file. It is a developer tool operating on a
-- dump the developer produced from their own game client, on their own machine —
-- not untrusted network input. We still harden it: the chunk is run with an EMPTY
-- environment via setfenv, so a dump cannot reach os/io/string or any global and
-- can only build tables. (Residual risk is limited to a pathological `while true`
-- hang on a hand-corrupted dump — the README rule is "never hand-edit a dump".)
--
-- Supports two shapes:
--   * `return { … }`       -> the returned table
--   * `RendererDB = { … }` -> the assigned global (unwrapping `.lastDump`)
local function loadDumpChunk(text)
  local fn, err = loadstring(text, "=dump")
  if not fn then return nil, "syntax error: " .. tostring(err) end
  local env = {}
  setfenv(fn, env) -- Lua 5.1 sandbox: dumps are pure data, need no globals
  local ok, res = pcall(fn)
  if not ok then return nil, "runtime error: " .. tostring(res) end

  if type(res) == "table" then return res end

  -- Assignment form: pick a global table, preferring RendererDB.
  local found = env.RendererDB
  if type(found) ~= "table" then
    for _, v in pairs(env) do
      if type(v) == "table" then found = v; break end
    end
  end
  if type(found) == "table" then
    if found.meta == nil and type(found.lastDump) == "table" then
      return found.lastDump
    end
    return found
  end
  return nil, "chunk did not return a table"
end

-- Build the indexed model from an already-loaded dump table.
function M.index(dump)
  if type(dump) ~= "table" then
    return nil, "dump is not a table"
  end
  if type(dump.meta) ~= "table" then
    return nil, "dump.meta is missing or not a table"
  end
  if dump.meta.schema ~= SCHEMA then
    return nil, "unsupported schema: expected " .. SCHEMA .. ", got " .. tostring(dump.meta.schema)
  end
  if type(dump.regions) ~= "table" then
    return nil, "dump.regions is missing or not a table (array)"
  end

  local byId, childrenOf = {}, {}
  for _, rec in ipairs(dump.regions) do
    if rec.id ~= nil then byId[rec.id] = rec end
  end
  for _, rec in ipairs(dump.regions) do
    local p = rec.parent
    if p ~= nil then
      local list = childrenOf[p]
      if not list then list = {}; childrenOf[p] = list end
      list[#list + 1] = rec
    end
  end

  return {
    meta = dump.meta,
    regions = dump.regions,
    byId = byId,
    childrenOf = childrenOf,
    root = byId[dump.meta.root],
  }
end

-- Parse dump text end-to-end.
function M.parse(text)
  local dump, err = loadDumpChunk(text)
  if not dump then return nil, err end
  return M.index(dump)
end

return M
