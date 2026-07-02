-- Detection rules over an indexed model (see lib/load.lua). Every rule is a pure
-- function (model, opts) -> findings[]; run() concatenates and ranks them.
--
-- Finding = { rule, severity, ids={id,...}, message, detail, suppressedBy? }
--   detail = { parts = { <partRef>, ... }, metrics = {...}, root = <partRef>? }
--   suppressedBy is set LATER by lib/chrome.classify (nil here => "real").
-- Geometry is UIParent units, bottom-left/Y-up. Rects come from record x/y/w/h.

local geom = require("lib.geom")

local M = {}

local DEFAULT_EPS = 0.5

local SEVERITY = {
  childOverflow  = "high",
  siblingOverlap = "high",
  outOfBounds    = "high",
  truncation     = "medium",
  zeroSize       = "medium",
  offscreen      = "low",
}
local SEV_ORDER = { high = 1, medium = 2, low = 3 }

local function hasGeom(rec)
  return type(rec.x) == "number" and type(rec.y) == "number"
    and type(rec.w) == "number" and type(rec.h) == "number"
end
local function isVisible(rec) return rec.visible == true end
local function rectOf(rec) return { x = rec.x, y = rec.y, w = rec.w, h = rec.h } end

-- FontString/Texture are "regions"; everything else (Frame, Button, ...) is frame-like.
local function isFrameType(rec) return rec.type ~= "FontString" and rec.type ~= "Texture" end

-- Compact, self-contained snapshot of a record for diagnostic reports.
local function partRef(rec)
  return {
    id = rec.id, type = rec.type, parent = rec.parent, parentKey = rec.parentKey,
    name = rec.name, drawLayer = rec.drawLayer, level = rec.level, strata = rec.strata,
    x = rec.x, y = rec.y, w = rec.w, h = rec.h,
    text = rec.text, stringWidth = rec.stringWidth,
    texture = rec.texture, atlas = rec.atlas,
  }
end

local function finding(rule, ids, message, detail)
  return { rule = rule, severity = SEVERITY[rule], ids = ids, message = message, detail = detail }
end

local function maxOf(o) return math.max(o.left, o.right, o.top, o.bottom) end

local function intersectRect(a, b)
  local x = math.max(a.x, b.x)
  local y = math.max(a.y, b.y)
  return { x = x, y = y,
    w = math.min(a.x + a.w, b.x + b.w) - x,
    h = math.min(a.y + a.h, b.y + b.h) - y }
end

-- Nearest ancestor with clipsChildren==true, walking parent links but STOPPING
-- before the root (root escape is outOfBounds' concern, not childOverflow's).
local function nearestClipAncestor(model, rec)
  local pid = rec.parent
  while pid ~= nil do
    if pid == model.meta.root then return nil end
    local anc = model.byId[pid]
    if not anc then return nil end
    if anc.clipsChildren == true and hasGeom(anc) then return anc end
    pid = anc.parent
  end
  return nil
end

function M.childOverflow(model, opts)
  local eps, out = opts.eps, {}
  for _, rec in ipairs(model.regions) do
    if isVisible(rec) and hasGeom(rec) then
      local clip = nearestClipAncestor(model, rec)
      if clip and geom.anyOverflow(rectOf(clip), rectOf(rec), eps) then
        local o = geom.overflow(rectOf(clip), rectOf(rec), eps)
        out[#out + 1] = finding("childOverflow", { rec.id, clip.id },
          tostring(rec.id) .. " overflows clipping parent " .. tostring(clip.id),
          { parts = { partRef(rec) }, root = partRef(clip),
            metrics = { overflow = o, maxOverflow = maxOf(o) } })
      end
    end
  end
  return out
end

function M.siblingOverlap(model, opts)
  local eps, out = opts.eps, {}
  for _, sibs in pairs(model.childrenOf) do
    for i = 1, #sibs do
      for j = i + 1, #sibs do
        local a, b = sibs[i], sibs[j]
        if isVisible(a) and isVisible(b) and hasGeom(a) and hasGeom(b) then
          local bothFrames = isFrameType(a) and isFrameType(b)
          local sameLayerRegions = (not isFrameType(a)) and (not isFrameType(b))
            and a.drawLayer ~= nil and a.drawLayer == b.drawLayer
          local eligible = bothFrames or sameLayerRegions
          -- Frames at different levels are intentionally stacked, not a bug.
          if eligible and bothFrames and a.level ~= nil and b.level ~= nil and a.level ~= b.level then
            eligible = false
          end
          if eligible and geom.intersects(rectOf(a), rectOf(b), eps) then
            local ra, rb = rectOf(a), rectOf(b)
            local containment = (geom.contains(ra, rb, eps) and "A⊇B")
              or (geom.contains(rb, ra, eps) and "B⊇A") or nil
            out[#out + 1] = finding("siblingOverlap", { a.id, b.id },
              tostring(a.id) .. " overlaps " .. tostring(b.id),
              { parts = { partRef(a), partRef(b) },
                metrics = {
                  intersect = intersectRect(ra, rb),
                  overlapArea = geom.intersectionArea(ra, rb),
                  areaA = ra.w * ra.h, areaB = rb.w * rb.h,
                  containment = containment,
                  sameLevel = (a.level == b.level),
                  sameLayer = (a.drawLayer == b.drawLayer),
                } })
          end
        end
      end
    end
  end
  return out
end

function M.outOfBounds(model, opts)
  local eps, out = opts.eps, {}
  local root = model.root
  if not (root and hasGeom(root)) then return out end
  local rootRect = rectOf(root)
  for _, rec in ipairs(model.regions) do
    if rec ~= root and isVisible(rec) and hasGeom(rec)
      and geom.anyOverflow(rootRect, rectOf(rec), eps) then
      local o = geom.overflow(rootRect, rectOf(rec), eps)
      out[#out + 1] = finding("outOfBounds", { rec.id },
        tostring(rec.id) .. " extends outside the root frame " .. tostring(root.id),
        { parts = { partRef(rec) }, root = partRef(root),
          metrics = { overflow = o, maxOverflow = maxOf(o),
            straddles = geom.intersects(rootRect, rectOf(rec), eps) } })
    end
  end
  return out
end

function M.truncation(model, opts)
  local eps, out = opts.eps, {}
  for _, rec in ipairs(model.regions) do
    if rec.type == "FontString" and isVisible(rec) then
      local byFlag = rec.truncated == true
      local byWidth = type(rec.stringWidth) == "number" and type(rec.w) == "number"
        and rec.stringWidth > rec.w + eps
      if byFlag or byWidth then
        local overflowPx = (type(rec.stringWidth) == "number" and type(rec.w) == "number")
          and (rec.stringWidth - rec.w) or nil
        out[#out + 1] = finding("truncation", { rec.id },
          'text truncated: "' .. tostring(rec.text or "") .. '"',
          { parts = { partRef(rec) },
            metrics = { stringWidth = rec.stringWidth, w = rec.w, overflowPx = overflowPx,
              byFlag = byFlag, byWidth = byWidth } })
      end
    end
  end
  return out
end

function M.zeroSize(model, opts)
  local eps, out = opts.eps, {}
  for _, rec in ipairs(model.regions) do
    if isVisible(rec) and hasGeom(rec) and geom.isEmpty(rectOf(rec), eps) then
      out[#out + 1] = finding("zeroSize", { rec.id },
        string.format("%s is visible but has zero size (%gx%g)", tostring(rec.id), rec.w, rec.h),
        { parts = { partRef(rec) }, metrics = { w = rec.w, h = rec.h } })
    end
  end
  return out
end

function M.offscreen(model, opts)
  local eps, out = opts.eps, {}
  local screen = model.meta.uiParent or model.meta.screen
  if not screen then return out end
  for _, rec in ipairs(model.regions) do
    if isVisible(rec) and hasGeom(rec) and geom.offscreen(rectOf(rec), screen, eps) then
      local r = rectOf(rec)
      out[#out + 1] = finding("offscreen", { rec.id },
        tostring(rec.id) .. " is entirely off-screen",
        { parts = { partRef(rec) },
          metrics = { screen = { w = screen.w, h = screen.h },
            off = {
              left = math.max(0, 0 - (r.x + r.w)),
              right = math.max(0, r.x - screen.w),
              bottom = math.max(0, 0 - (r.y + r.h)),
              top = math.max(0, r.y - screen.h),
            } } })
    end
  end
  return out
end

local RULES = { M.childOverflow, M.siblingOverlap, M.outOfBounds, M.truncation, M.zeroSize, M.offscreen }

function M.run(model, opts)
  local o = { eps = (opts and opts.eps) or DEFAULT_EPS }
  local all = {}
  for _, rule in ipairs(RULES) do
    for _, f in ipairs(rule(model, o)) do all[#all + 1] = f end
  end
  table.sort(all, function(x, y)
    local sx, sy = SEV_ORDER[x.severity] or 9, SEV_ORDER[y.severity] or 9
    if sx ~= sy then return sx < sy end
    if x.rule ~= y.rule then return x.rule < y.rule end
    return tostring(x.ids[1]) < tostring(y.ids[1])
  end)
  return all
end

M.SEVERITY = SEVERITY
M.DEFAULT_EPS = DEFAULT_EPS
return M
