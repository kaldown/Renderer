-- Render an indexed model to an SVG wireframe string.
--   * viewport = the root frame rect (fallback: the UIParent box).
--   * WoW is bottom-left / Y-up; SVG is top-left / Y-down, so Y is flipped.
--   * Only visible regions are drawn. Frames = stroked outline; Textures =
--     translucent labeled box; FontStrings = box + their real text.
--   * Regions named by a childOverflow / siblingOverlap / outOfBounds finding
--     are drawn red.

local M = {}

local COLLISION_RULES = { childOverflow = true, siblingOverlap = true, outOfBounds = true }

local function esc(s)
  s = tostring(s or "")
  s = s:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;")
  return s
end

-- Compact number formatting for SVG coordinates (trim trailing zeros).
local function fnum(x)
  local s = string.format("%.2f", x)
  s = s:gsub("(%..-)0+$", "%1"):gsub("%.$", "")
  return s
end

local function hasGeom(r)
  return type(r.x) == "number" and type(r.y) == "number"
    and type(r.w) == "number" and type(r.h) == "number"
end

function M.render(model, findings, opts)
  opts = opts or {}
  local meta = model.meta or {}
  local root = model.root

  -- Viewport = bounding box of the root frame AND every visible region, so that
  -- regions escaping the root (the ones we most want to see) are not clipped.
  -- The root itself is drawn as an ordinary frame, giving a reference boundary.
  local minx, miny, maxx, maxy
  local function grow(r)
    if not minx then
      minx, miny, maxx, maxy = r.x, r.y, r.x + r.w, r.y + r.h
    else
      minx, miny = math.min(minx, r.x), math.min(miny, r.y)
      maxx, maxy = math.max(maxx, r.x + r.w), math.max(maxy, r.y + r.h)
    end
  end
  if root and hasGeom(root) then grow(root) end
  for _, rec in ipairs(model.regions) do
    if rec.visible == true and hasGeom(rec) then grow(rec) end
  end
  if not minx then -- nothing drawable; fall back to the UIParent box
    local up = meta.uiParent or { w = 100, h = 100 }
    minx, miny, maxx, maxy = 0, 0, up.w, up.h
  end
  local margin = math.max(4, math.max(maxx - minx, maxy - miny) * 0.04)
  local view = { x = minx - margin, y = miny - margin,
                 w = (maxx - minx) + 2 * margin, h = (maxy - miny) + 2 * margin }
  local W, H = view.w, view.h

  local red, muted = {}, {}
  for _, f in ipairs(findings or {}) do
    if COLLISION_RULES[f.rule] and not f.suppressedBy then
      for _, id in ipairs(f.ids) do red[id] = true end
    end
  end
  for _, f in ipairs(findings or {}) do
    if COLLISION_RULES[f.rule] and f.suppressedBy then
      for _, id in ipairs(f.ids) do if not red[id] then muted[id] = true end end
    end
  end

  local function mapx(x) return x - view.x end
  local function mapy(y, h) return H - (y - view.y) - h end -- Y flip

  local out = {}
  local function emit(s) out[#out + 1] = s end

  emit(string.format(
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %s %s" width="%s" height="%s" font-family="sans-serif" font-size="6">',
    fnum(W), fnum(H), fnum(W), fnum(H)))
  emit(string.format('<rect x="0" y="0" width="%s" height="%s" fill="#1b1b1b"/>', fnum(W), fnum(H)))

  for _, rec in ipairs(model.regions) do
    if rec.visible == true and hasGeom(rec) then
      local x, y = mapx(rec.x), mapy(rec.y, rec.h)
      local w, h = math.max(rec.w, 0), math.max(rec.h, 0)
      local isRed = red[rec.id]
      local isText = rec.type == "FontString"
      local isTex = rec.type == "Texture"

      local stroke, fill, fillOp
      if isRed then
        stroke, fill, fillOp = "#ff4040", "#ff4040", "0.18"
      elseif muted[rec.id] then
        stroke, fill, fillOp = "#c8a24a", "#c8a24a", "0.10"
      elseif isText then
        stroke, fill, fillOp = "#88ccff", "#000000", "0"
      elseif isTex then
        stroke, fill, fillOp = "#aaaaaa", "#aaaaaa", "0.12"
      else
        stroke, fill, fillOp = "#66aa66", "#000000", "0"
      end

      local tip = tostring(rec.id)
      if rec.texture ~= nil then tip = tip .. " tex=" .. tostring(rec.texture) end
      if rec.atlas then tip = tip .. " atlas=" .. tostring(rec.atlas) end
      emit(string.format(
        '<rect x="%s" y="%s" width="%s" height="%s" fill="%s" fill-opacity="%s" stroke="%s" stroke-width="0.4"><title>%s</title></rect>',
        fnum(x), fnum(y), fnum(w), fnum(h), fill, fillOp, stroke, esc(tip)))

      if isText and rec.text and rec.text ~= "" then
        emit(string.format('<text x="%s" y="%s" fill="#e8e8e8">%s</text>',
          fnum(x + 1), fnum(y + h - 1.5), esc(rec.text)))
      else
        emit(string.format('<text x="%s" y="%s" fill="#7f7f7f" font-size="4">%s</text>',
          fnum(x + 1), fnum(y + 4), esc(rec.id)))
      end
    end
  end

  emit("</svg>")
  return table.concat(out, "\n")
end

return M
