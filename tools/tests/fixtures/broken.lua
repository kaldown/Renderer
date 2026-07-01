-- A dump engineered to trip every detection rule exactly once (plus some
-- realistic overlap between rules). Root R is 100x100 at (50,50); the screen
-- (meta.uiParent) is 200x200, so there is off-root-but-on-screen space and
-- off-screen space to the left of x=0.
return {
  meta = {
    schema = 1,
    root = "R",
    generatedAt = "2026-07-01 00:00:00",
    addon = { name = "Renderer", version = "1.0.0" },
    screen = { w = 400, h = 400 },
    uiParent = { w = 200, h = 200 },
    uiParentScale = 1,
  },
  regions = {
    { id = "R", type = "Frame", parent = nil, x = 50, y = 50, w = 100, h = 100,
      shown = true, visible = true, alpha = 1, strata = "MEDIUM", level = 1, clipsChildren = true },

    -- siblingOverlap: two visible frames, same parent, same level, overlapping
    { id = "Panel.A", type = "Frame", parent = "R", x = 60, y = 60, w = 20, h = 20,
      shown = true, visible = true, level = 2 },
    { id = "Panel.B", type = "Frame", parent = "R", x = 70, y = 60, w = 20, h = 20,
      shown = true, visible = true, level = 2 },

    -- childOverflow: Spill pokes past its INNER clipping panel Clip (not the root)
    { id = "Panel.Clip", type = "Frame", parent = "R", x = 60, y = 100, w = 30, h = 30,
      shown = true, visible = true, level = 2, clipsChildren = true },
    { id = "Panel.Clip.Spill", type = "Texture", parent = "Panel.Clip", x = 80, y = 110, w = 20, h = 10,
      shown = true, visible = true, drawLayer = "ARTWORK" },

    -- outOfBounds: escapes the root frame on the right, still on-screen
    { id = "Panel.Escaped", type = "Frame", parent = "R", x = 160, y = 100, w = 20, h = 20,
      shown = true, visible = true, level = 2 },

    -- truncation: flagged both by the truncated flag and stringWidth > w
    { id = "Panel.Label", type = "FontString", parent = "R", x = 60, y = 140, w = 20, h = 10,
      shown = true, visible = true, text = "Some long label", stringWidth = 80, truncated = true,
      justifyH = "LEFT", drawLayer = "OVERLAY" },

    -- zeroSize: visible but zero width
    { id = "Panel.Ghost", type = "Texture", parent = "R", x = 62, y = 62, w = 0, h = 10,
      shown = true, visible = true, drawLayer = "ARTWORK" },

    -- offscreen: entirely left of the screen (also out of the root's bounds)
    { id = "Panel.Gone", type = "Frame", parent = "R", x = -30, y = 60, w = 20, h = 20,
      shown = true, visible = true, level = 2 },
  },
}
