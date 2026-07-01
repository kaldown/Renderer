-- Chrome suppression: classify raw findings (from lib/checks) as designed chrome
-- vs real bugs, WITHOUT deleting anything. classify() sets finding.suppressedBy
-- (a reason string; nil => real) and finding.detail.suppression = { by, basis }.
--
-- Design principles (documented in PROTOCOL.md §5):
--   * Geometry/structure is the PRIMARY signal (generalizes to any addon).
--   * Blizzard name conventions are a SECONDARY signal that may only demote in
--     combination with geometric evidence; a name match alone never suppresses.

local M = {}

local DEFAULTS = {
  edgeMargin = 8,          -- outOfBounds: overflow <= this (UIParent px) => decorative edge
  stateOverlapFrac = 0.6,  -- buttonState: overlap area >= frac of the smaller region
  tabSliverFrac = 0.25,    -- abuttingTabs: named-tab overlap area <= frac of the smaller region
  -- sliverAbutment: geometry-only abutment. Calibrated on a real GFAHAuctionFrame
  -- dump where designed sort-header slivers measured frac <= 0.094 while the genuine
  -- too-narrow Name/Level collision measured 0.19. 0.12 catches the former with margin
  -- and stays well below the latter, so it can never hide the real bug.
  sliverFrac = 0.12,
}

-- Anchored Lua patterns, matched against a part's name/parentKey/id.
local OOB_NAME_PATTERNS = {
  "CloseButton$", "Tab%d+$",
  "Bot$", "BotLeft$", "BotRight$", "Top$", "TopLeft$", "TopRight$", "Left$", "Right$",
}
-- Button *state* suffixes only (Icon is content art, not a state, so it is handled
-- by textOverTexture/decorativeLayer/containment instead of masquerading as state).
local STATE_PATTERNS = { "Highlight$", "Pushed$", "Disabled$", "Normal$", "Checked$" }
local TAB_PATTERNS = { "Tab%d+$" }

local function fmt(n) return string.format("%.3g", n) end

-- Return the first pattern in `patterns` matching the part's name / parentKey / id /
-- parent. The parent id is included so a chrome part whose own name is generic
-- (e.g. a tab-strip's "…MiddleTexture") is still recognized by its "…TabN" parent.
local function matchesAny(part, patterns)
  -- Build a hole-free list: `t[#t+1] = nil` is a no-op, so nil fields (e.g. a
  -- missing parentKey) are skipped rather than truncating the array under ipairs.
  local candidates = {}
  candidates[#candidates + 1] = part.name
  candidates[#candidates + 1] = part.parentKey
  candidates[#candidates + 1] = part.id
  candidates[#candidates + 1] = part.parent
  for _, p in ipairs(patterns) do
    for _, c in ipairs(candidates) do
      if type(c) == "string" and c:match(p) then return p end
    end
  end
  return nil
end

-- ---- outOfBounds suppressors -------------------------------------------------

local function smallOverflow(f, _model, opts)
  local m = f.detail.metrics
  if m.maxOverflow <= opts.edgeMargin then
    return "smallOverflow",
      string.format("maxOverflow %spx <= edgeMargin %s", fmt(m.maxOverflow), fmt(opts.edgeMargin))
  end
end

local function namedChromeAtEdge(f, _model, _opts)
  if not f.detail.metrics.straddles then return end -- geometric gate: must straddle the boundary
  local p = matchesAny(f.detail.parts[1], OOB_NAME_PATTERNS)
  if p then return "namedChromeAtEdge", string.format("name~%q & straddles root edge", p) end
end

-- ---- siblingOverlap suppressors ---------------------------------------------

local function containment(f, _model, _opts)
  local c = f.detail.metrics.containment
  if c then return "containment", "one rect contains the other (" .. c .. ")" end
end

-- Text drawn over an icon/row art is designed layering, not a bug. Real text
-- collisions (the target case) are text-vs-text, so this can't hide them.
local function textOverTexture(f, _model, _opts)
  local a, b = f.detail.parts[1], f.detail.parts[2]
  local types = { [tostring(a.type)] = true, [tostring(b.type)] = true }
  if types.FontString and types.Texture then
    return "textOverTexture", "a FontString drawn over a Texture (designed layering)"
  end
end

local function decorativeLayer(f, _model, _opts)
  for _, part in ipairs(f.detail.parts) do
    if part.type == "Texture" and (part.drawLayer == "BACKGROUND" or part.drawLayer == "BORDER") then
      return "decorativeLayer", "texture on drawLayer " .. tostring(part.drawLayer)
    end
  end
end

local function buttonState(f, _model, opts)
  local m = f.detail.metrics
  local a, b = f.detail.parts[1], f.detail.parts[2]
  if matchesAny(a, STATE_PATTERNS) and matchesAny(b, STATE_PATTERNS) then
    local smaller = math.min(m.areaA, m.areaB)
    if smaller > 0 and m.overlapArea >= opts.stateOverlapFrac * smaller then
      return "buttonState",
        string.format("both match a state suffix & overlap %s of the smaller region",
          fmt(m.overlapArea / smaller))
    end
  end
end

local function abuttingTabs(f, _model, opts)
  local m = f.detail.metrics
  local a, b = f.detail.parts[1], f.detail.parts[2]
  if matchesAny(a, TAB_PATTERNS) and matchesAny(b, TAB_PATTERNS) then
    local smaller = math.min(m.areaA, m.areaB)
    if smaller > 0 and m.overlapArea <= opts.tabSliverFrac * smaller then
      return "abuttingTabs",
        string.format("both Tab#, overlap only %s of the smaller region (sliver)",
          fmt(m.overlapArea / smaller))
    end
  end
end

-- Geometry-only backstop for abutting siblings: a thin overlap sliver (relative to
-- the smaller region) is designed adjacency (column headers, paging buttons), not a
-- collision. No name signal, so this generalizes to any addon; the fraction is set
-- (see DEFAULTS.sliverFrac) safely below a genuinely too-narrow-column collision.
local function sliverAbutment(f, _model, opts)
  local m = f.detail.metrics
  if m.containment then return end -- containment is its own suppressor / not a sliver
  local smaller = math.min(m.areaA, m.areaB)
  if smaller > 0 and m.overlapArea <= opts.sliverFrac * smaller then
    return "sliverAbutment",
      string.format("overlap only %s of the smaller region (sliver <= %s)",
        fmt(m.overlapArea / smaller), fmt(opts.sliverFrac))
  end
end

-- First-match-wins, per rule.
local SUPPRESSORS = {
  outOfBounds    = { smallOverflow, namedChromeAtEdge },
  siblingOverlap = { containment, textOverTexture, decorativeLayer, buttonState, abuttingTabs, sliverAbutment },
}

-- Mutate each finding in place, tagging designed chrome. Returns `findings`.
function M.classify(findings, model, opts)
  opts = opts or {}
  local o = {
    edgeMargin = opts.edgeMargin or DEFAULTS.edgeMargin,
    stateOverlapFrac = opts.stateOverlapFrac or DEFAULTS.stateOverlapFrac,
    tabSliverFrac = opts.tabSliverFrac or DEFAULTS.tabSliverFrac,
    sliverFrac = opts.sliverFrac or DEFAULTS.sliverFrac,
  }
  for _, f in ipairs(findings) do
    local supps = SUPPRESSORS[f.rule]
    if supps and f.detail then
      for _, s in ipairs(supps) do
        local reason, basis = s(f, model, o)
        if reason then
          f.suppressedBy = reason
          f.detail.suppression = { by = reason, basis = basis }
          break
        end
      end
    end
  end
  return findings
end

M.DEFAULTS = DEFAULTS
return M
