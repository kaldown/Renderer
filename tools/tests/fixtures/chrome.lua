-- A frame reproducing every DESIGNED-chrome pattern the checker must suppress,
-- plus ONE genuine bug that must stay "real". Root CH is 200x200 at (100,100)
-- (spans 100..300 on both axes); the screen (uiParent) is 500x500.
--   Suppressed (12): CloseButton + Tab1 + Tab2 (outOfBounds, straddle edge),
--     BotLeft backdrop texture (outOfBounds, <margin), Tab1/Tab2 (abutting),
--     RatingBG ⊇ Star1..5 (containment x5), OkayButton Normal/Highlight (state),
--     Row2Label over Row2Icon (textOverTexture).
--   REAL (2): Row1Name overlaps Row1Level, and Row1Name is truncated.
return {
  meta = {
    schema = 1, root = "CH",
    generatedAt = "2026-07-01 00:00:00",
    addon = { name = "Renderer", version = "1.0.0" },
    screen = { w = 500, h = 500 }, uiParent = { w = 500, h = 500 }, uiParentScale = 1,
  },
  regions = {
    { id = "CH", name = "CH", type = "Frame", parent = nil, x = 100, y = 100, w = 200, h = 200,
      shown = true, visible = true, level = 1 },

    -- outOfBounds chrome: close button straddling the top-right corner (overflow 15 > margin)
    { id = "CHCloseButton", name = "CHCloseButton", type = "Button", parent = "CH",
      x = 285, y = 285, w = 30, h = 30, shown = true, visible = true },

    -- outOfBounds chrome: two tabs hanging below, overlapping the root bottom edge by 4px,
    -- and abutting each other by 5px
    { id = "CHTab1", name = "CHTab1", type = "Button", parent = "CH",
      x = 140, y = 76, w = 60, h = 28, shown = true, visible = true },
    { id = "CHTab2", name = "CHTab2", type = "Button", parent = "CH",
      x = 195, y = 76, w = 60, h = 28, shown = true, visible = true },

    -- outOfBounds chrome: backdrop corner texture poking 3px past the bottom-left corner
    { id = "CHBotLeft", name = "CHBotLeft", type = "Texture", parent = "CH", drawLayer = "BACKGROUND",
      x = 97, y = 97, w = 20, h = 20, shown = true, visible = true },

    -- siblingOverlap chrome: a background frame fully containing five star buttons (same level)
    { id = "CHRatingBG", name = "CHRatingBG", type = "Frame", parent = "CH", level = 5,
      x = 120, y = 200, w = 120, h = 30, shown = true, visible = true },
    { id = "CHStar1", name = "CHStar1", type = "Button", parent = "CH", level = 5, x = 122, y = 205, w = 20, h = 20, shown = true, visible = true },
    { id = "CHStar2", name = "CHStar2", type = "Button", parent = "CH", level = 5, x = 144, y = 205, w = 20, h = 20, shown = true, visible = true },
    { id = "CHStar3", name = "CHStar3", type = "Button", parent = "CH", level = 5, x = 166, y = 205, w = 20, h = 20, shown = true, visible = true },
    { id = "CHStar4", name = "CHStar4", type = "Button", parent = "CH", level = 5, x = 188, y = 205, w = 20, h = 20, shown = true, visible = true },
    { id = "CHStar5", name = "CHStar5", type = "Button", parent = "CH", level = 5, x = 210, y = 205, w = 20, h = 20, shown = true, visible = true },

    -- siblingOverlap chrome: a button's Normal/Highlight state textures, heavily overlapping
    -- but NOT containing each other (offset by 2px, same size)
    { id = "CHOkayButton", name = "CHOkayButton", type = "Button", parent = "CH",
      x = 120, y = 120, w = 40, h = 20, shown = true, visible = true },
    { id = "CHOkayButtonNormal", name = "CHOkayButtonNormal", type = "Texture", parent = "CHOkayButton",
      drawLayer = "ARTWORK", x = 120, y = 120, w = 40, h = 20, shown = true, visible = true },
    { id = "CHOkayButtonHighlight", name = "CHOkayButtonHighlight", type = "Texture", parent = "CHOkayButton",
      drawLayer = "ARTWORK", x = 122, y = 120, w = 40, h = 20, shown = true, visible = true },

    -- THE REAL BUG: a browse row whose Name column is too narrow, so the name truncates
    -- and the Name FontString overlaps the Level FontString on the same OVERLAY layer.
    { id = "CHRow1", name = "CHRow1", type = "Frame", parent = "CH",
      x = 120, y = 150, w = 150, h = 16, shown = true, visible = true },
    { id = "CHRow1Name", name = "CHRow1Name", type = "FontString", parent = "CHRow1", drawLayer = "OVERLAY",
      x = 122, y = 152, w = 90, h = 12, shown = true, visible = true,
      text = "Notched Shortsword", stringWidth = 140, truncated = true, justifyH = "LEFT" },
    { id = "CHRow1Level", name = "CHRow1Level", type = "FontString", parent = "CHRow1", drawLayer = "OVERLAY",
      x = 200, y = 152, w = 30, h = 12, shown = true, visible = true, text = "42" },

    -- textOverTexture chrome: a label FontString partially overlapping a same-layer row icon Texture
    -- (neither contains the other, both OVERLAY) -- designed text-over-art, must be suppressed.
    { id = "CHRow2", name = "CHRow2", type = "Frame", parent = "CH",
      x = 120, y = 170, w = 150, h = 14, shown = true, visible = true },
    { id = "CHRow2Label", name = "CHRow2Label", type = "FontString", parent = "CHRow2", drawLayer = "OVERLAY",
      x = 122, y = 172, w = 60, h = 10, shown = true, visible = true, text = "OK" },
    { id = "CHRow2Icon", name = "CHRow2Icon", type = "Texture", parent = "CHRow2", drawLayer = "OVERLAY",
      x = 170, y = 172, w = 20, h = 10, shown = true, visible = true },

    -- outOfBounds chrome via PARENT name: a tab-strip texture whose OWN name does not
    -- end in Tab#, but whose parent (CHTab3) does. Both straddle the bottom edge (>margin),
    -- so only the parent-name match can demote the texture. Placed clear of CHTab1/CHTab2.
    { id = "CHTab3", name = "CHTab3", type = "Button", parent = "CH",
      x = 260, y = 76, w = 40, h = 28, shown = true, visible = true },
    { id = "CHTab3MiddleTexture", name = "CHTab3MiddleTexture", type = "Texture", parent = "CHTab3",
      drawLayer = "ARTWORK", x = 262, y = 80, w = 30, h = 24, shown = true, visible = true },

    -- siblingOverlap chrome via GEOMETRY only: two same-level sibling buttons with
    -- non-chrome names abutting by a 2px sliver (frac 0.05) -- designed adjacency, no
    -- name pattern applies, so only the geometric sliver test can suppress it.
    { id = "CHSortA", name = "CHSortA", type = "Button", parent = "CH", level = 2,
      x = 130, y = 250, w = 40, h = 16, shown = true, visible = true },
    { id = "CHSortB", name = "CHSortB", type = "Button", parent = "CH", level = 2,
      x = 168, y = 250, w = 40, h = 16, shown = true, visible = true },
  },
}
