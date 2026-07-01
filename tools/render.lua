#!/usr/bin/env lua5.1
-- Renderer consumer CLI.
--   lua5.1 tools/render.lua exchange/ui-dump.lua          -> ui-dump.svg + ui-dump.report.txt
--   lua5.1 tools/render.lua exchange/ui-dump.lua --all     -> also list suppressed chrome
--   lua5.1 tools/render.lua -                              -> read a `return {…}` dump from stdin
-- Also usable as a module: require("render").process(text, opts) -> { model, findings, report, svg }.

local function bootstrap()
  local a0 = (arg and arg[0]) or "tools/render.lua"
  local dir = a0:gsub("[^/\\]*$", "")
  if dir == "" then dir = "./" end
  package.path = dir .. "?.lua;" .. package.path
end
bootstrap()

local load = require("lib.load")
local checks = require("lib.checks")
local chrome = require("lib.chrome")
local svg = require("lib.svg")
local report = require("lib.report")

local M = {}

-- Pure core: dump text -> artifacts. Returns nil, err on a bad dump.
function M.process(text, opts)
  opts = opts or {}
  local model, err = load.parse(text)
  if not model then return nil, err end
  local findings = checks.run(model, opts)
  chrome.classify(findings, model, opts)
  return {
    model = model,
    findings = findings,
    report = report.format(findings, model, opts),
    svg = svg.render(model, findings, opts),
  }
end

local function readAll(path)
  local fh, e = io.open(path, "r")
  if not fh then return nil, e end
  local s = fh:read("*a"); fh:close(); return s
end
local function writeAll(path, s)
  local fh, e = io.open(path, "w")
  if not fh then return nil, e end
  fh:write(s); fh:close(); return true
end

-- CLI entry. Returns a process exit code.
function M.main(argv)
  argv = argv or {}
  local path, all
  for _, a in ipairs(argv) do
    if a == "--all" then all = true
    elseif not path then path = a end
  end

  local text, rerr
  if path and path ~= "-" then
    text, rerr = readAll(path)
    if not text then
      io.stderr:write("cannot read " .. tostring(path) .. ": " .. tostring(rerr) .. "\n")
      return 2
    end
  else
    text = io.read("*a") or ""
  end

  local res, err = M.process(text, { all = all })
  if not res then
    io.stderr:write("dump error: " .. tostring(err) .. "\n")
    return 2
  end

  print(res.report)

  if path and path ~= "-" then
    local base = path:gsub("%.lua$", "")
    if writeAll(base .. ".svg", res.svg) then io.stderr:write("wrote " .. base .. ".svg\n") end
    if writeAll(base .. ".report.txt", res.report .. "\n") then io.stderr:write("wrote " .. base .. ".report.txt\n") end
  end
  return 0
end

if arg and arg[0] and arg[0]:match("render%.lua$") then
  os.exit(M.main(arg))
end

return M
