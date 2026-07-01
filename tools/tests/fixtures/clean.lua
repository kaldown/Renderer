-- A well-behaved dump: everything visible, inside the root, non-overlapping,
-- non-truncated, non-empty, on-screen. checks.run() must return zero findings.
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
    { id = "R.Header", type = "FontString", parent = "R", x = 60, y = 130, w = 80, h = 12,
      shown = true, visible = true, text = "Hi", stringWidth = 10, truncated = false, drawLayer = "OVERLAY" },
    { id = "R.Body", type = "Frame", parent = "R", x = 60, y = 60, w = 80, h = 50,
      shown = true, visible = true, level = 2 },
    { id = "R.Body.Item", type = "Texture", parent = "R.Body", x = 70, y = 70, w = 20, h = 20,
      shown = true, visible = true, drawLayer = "ARTWORK" },
  },
}
