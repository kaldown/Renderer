-- Format findings (from lib/checks, classified by lib/chrome) into a diagnostic,
-- human/LLM-readable text report. Each finding renders as a self-contained block
-- so a reader can debug from the text alone. Real findings show by default;
-- suppressed chrome is summarized as a count unless opts.all is set.

local artdb = require("lib.artdb")

local M = {}

local function fnum(x)
  if type(x) ~= "number" then return tostring(x) end
  local s = string.format("%.2f", x)
  s = s:gsub("(%..-)0+$", "%1"):gsub("%.$", "")
  return s
end

local function rectStr(p)
  return string.format("(%s,%s %sx%s)", fnum(p.x), fnum(p.y), fnum(p.w), fnum(p.h))
end

local function partLine(p)
  local bits = { "  ", tostring(p.id), " : ", tostring(p.type or "?") }
  if p.parent then bits[#bits + 1] = " parent=" .. tostring(p.parent) end
  if p.parentKey then bits[#bits + 1] = " key=" .. tostring(p.parentKey) end
  if p.drawLayer then bits[#bits + 1] = " layer=" .. tostring(p.drawLayer) end
  if p.level ~= nil then bits[#bits + 1] = " level=" .. tostring(p.level) end
  bits[#bits + 1] = " rect=" .. rectStr(p)
  if p.text and p.text ~= "" then bits[#bits + 1] = ' text="' .. tostring(p.text) .. '"' end
  if p.stringWidth ~= nil then bits[#bits + 1] = " strW=" .. fnum(p.stringWidth) end
  if p.texture ~= nil then bits[#bits + 1] = " tex=" .. tostring(p.texture) end
  if p.atlas then bits[#bits + 1] = " atlas=" .. tostring(p.atlas) end
  return table.concat(bits)
end

local function metricsLine(f)
  local m = f.detail and f.detail.metrics
  if not m then return "  (no metrics)" end
  local r = f.rule
  if r == "outOfBounds" then
    local o = m.overflow or {}
    return string.format("  overflow L%s R%s T%s B%s | max=%s | straddles=%s",
      fnum(o.left or 0), fnum(o.right or 0), fnum(o.top or 0), fnum(o.bottom or 0),
      fnum(m.maxOverflow or 0), tostring(m.straddles))
  elseif r == "childOverflow" then
    local o = m.overflow or {}
    return string.format("  overflow L%s R%s T%s B%s | max=%s | clip=%s",
      fnum(o.left or 0), fnum(o.right or 0), fnum(o.top or 0), fnum(o.bottom or 0),
      fnum(m.maxOverflow or 0), tostring(f.detail.root and f.detail.root.id))
  elseif r == "siblingOverlap" then
    local i = m.intersect or {}
    return string.format("  overlap=%s area=%s | sameLevel=%s sameLayer=%s | containment=%s",
      rectStr(i), fnum(m.overlapArea or 0), tostring(m.sameLevel), tostring(m.sameLayer),
      tostring(m.containment or "none"))
  elseif r == "truncation" then
    return string.format("  stringWidth=%s w=%s overflowPx=%s (byFlag=%s byWidth=%s)",
      fnum(m.stringWidth), fnum(m.w), fnum(m.overflowPx or 0), tostring(m.byFlag), tostring(m.byWidth))
  elseif r == "zeroSize" then
    return string.format("  size=%sx%s", fnum(m.w), fnum(m.h))
  elseif r == "offscreen" then
    local o = m.off or {}
    return string.format("  off L%s R%s T%s B%s | screen=%sx%s",
      fnum(o.left or 0), fnum(o.right or 0), fnum(o.top or 0), fnum(o.bottom or 0),
      fnum((m.screen or {}).w), fnum((m.screen or {}).h))
  end
  return "  (no metrics)"
end

local function block(f)
  local lines = {}
  local tag = f.suppressedBy and ("[chrome: " .. f.suppressedBy .. "]") or "[REAL]"
  lines[#lines + 1] = string.format("%s %s (%s): %s", tag, f.rule, string.upper(f.severity), f.message)
  if f.detail and f.detail.parts then
    for _, p in ipairs(f.detail.parts) do lines[#lines + 1] = partLine(p) end
  end
  lines[#lines + 1] = metricsLine(f)
  if f.suppressedBy and f.detail and f.detail.suppression then
    lines[#lines + 1] = "  suppressed: " .. tostring(f.detail.suppression.basis)
  end
  lines[#lines + 1] = "  ids: " .. table.concat(f.ids, ", ")
  return table.concat(lines, "\n")
end

function M.format(findings, model, opts)
  opts = opts or {}
  local n = (model and model.regions) and #model.regions or 0
  local real, chrome = {}, {}
  for _, f in ipairs(findings) do
    if f.suppressedBy then chrome[#chrome + 1] = f else real[#real + 1] = f end
  end

  local lines = {}
  if #real == 0 then
    lines[#lines + 1] = string.format("No layout issues found (%d regions checked).", n)
  else
    local counts = { high = 0, medium = 0, low = 0 }
    for _, f in ipairs(real) do counts[f.severity] = (counts[f.severity] or 0) + 1 end
    lines[#lines + 1] = string.format(
      "%d real issue(s) across %d regions - %d high, %d medium, %d low",
      #real, n, counts.high, counts.medium, counts.low)
    lines[#lines + 1] = string.rep("-", 60)
    for _, f in ipairs(real) do lines[#lines + 1] = block(f) end
  end

  if #chrome > 0 then
    lines[#lines + 1] = ""
    if opts.all then
      lines[#lines + 1] = string.format("--- %d suppressed as chrome ---", #chrome)
      for _, f in ipairs(chrome) do lines[#lines + 1] = block(f) end
    else
      lines[#lines + 1] = string.format(
        "%d finding(s) suppressed as chrome - run with --all to see them", #chrome)
    end
  end

  local warns = artdb.paintedWarnings(model)
  if #warns > 0 then
    lines[#lines + 1] = ""
    lines[#lines + 1] = string.format(
      "WARNING: painted-chrome art present - %d region(s) paint files with known painted pseudo-widgets", #warns)
    lines[#lines + 1] = "(title strips, button plates). Geometry-only reasoning is unsafe inside their bounds;"
    lines[#lines + 1] = "see PROTOCOL.md 'What dumps cannot prove'."
    for _, w in ipairs(warns) do
      lines[#lines + 1] = string.format("  %s tex=%s - %s", tostring(w.id), tostring(w.fileID), w.label)
    end
  end

  lines[#lines + 1] = ""
  lines[#lines + 1] = "Guide: PROTOCOL.md (beside render.lua) - how to dump, transpose, re-render, and read this report & SVG."

  return table.concat(lines, "\n")
end

return M
