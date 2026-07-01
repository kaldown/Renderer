-- Pure rectangle math. Rects are { x = left, y = bottom, w, h } in UIParent units
-- (WoW's bottom-left / Y-up convention). Origin choice is irrelevant to these
-- operations — they only compare edges — so the same code serves the checker.

local M = {}

function M.right(r) return r.x + r.w end
function M.top(r) return r.y + r.h end

-- 1-D overlap length of [aMin, aMin+aLen] and [bMin, bMin+bLen] (negative if disjoint).
local function overlap1(aMin, aLen, bMin, bLen)
  return math.min(aMin + aLen, bMin + bLen) - math.max(aMin, bMin)
end

-- True when the rects share more than `eps` on BOTH axes (touching edges => false).
function M.intersects(a, b, eps)
  eps = eps or 0
  return overlap1(a.x, a.w, b.x, b.w) > eps and overlap1(a.y, a.h, b.y, b.h) > eps
end

function M.intersectionArea(a, b)
  local ox = overlap1(a.x, a.w, b.x, b.w)
  local oy = overlap1(a.y, a.h, b.y, b.h)
  if ox <= 0 or oy <= 0 then return 0 end
  return ox * oy
end

-- True when `inner` sits within `outer`, allowing `eps` slack on each side.
function M.contains(outer, inner, eps)
  eps = eps or 0
  return inner.x >= outer.x - eps
    and inner.y >= outer.y - eps
    and M.right(inner) <= M.right(outer) + eps
    and M.top(inner) <= M.top(outer) + eps
end

local function pos(v, eps) return v > eps and v or 0 end

-- Per-side amount `inner` pokes past `outer` (0 when within eps).
function M.overflow(outer, inner, eps)
  eps = eps or 0
  return {
    left   = pos(outer.x - inner.x, eps),
    right  = pos(M.right(inner) - M.right(outer), eps),
    bottom = pos(outer.y - inner.y, eps),
    top    = pos(M.top(inner) - M.top(outer), eps),
  }
end

function M.anyOverflow(outer, inner, eps)
  local o = M.overflow(outer, inner, eps)
  return o.left > 0 or o.right > 0 or o.bottom > 0 or o.top > 0
end

function M.isEmpty(r, eps)
  eps = eps or 0
  return r.w <= eps or r.h <= eps
end

-- True when `r` lies fully past one of the screen edges. Position-based (not
-- area-based) so a degenerate zero-size rect sitting on-screen is NOT reported
-- off-screen (that case is zeroSize's job).
function M.offscreen(r, screen, eps)
  eps = eps or 0
  return M.right(r) <= eps            -- entirely left of x=0
    or r.x >= screen.w - eps          -- entirely right of the screen
    or M.top(r) <= eps                -- entirely below y=0
    or r.y >= screen.h - eps          -- entirely above the screen
end

return M
