-- Known painted-chrome art: texture files whose PIXELS contain designed pseudo-widgets
-- (window title strips, recessed button plates, inset borders). Geometry dumps cannot see
-- painted content (PROTOCOL.md "What dumps cannot prove"), so the report warns whenever a
-- visible region paints one of these files.
--
-- Tier 0 = fileID -> short label only. Tier 1 (docs/research-art-aware-dumps.md in the
-- Renderer repo) will add feature rects in texcoord space + real findings.
--
-- To add an entry: find the fileID in a dump (`texture = <number>` on the Texture record),
-- identify the file (community listfile / Gethe wow-ui-textures), and describe what is painted.

local M = {}

-- Verified on a real 1.15.8 GFAHAuctionFrame dump (2026-07-02). The AuctionFrame six-slice
-- family paints a title-bar strip across the Top* slices and button plates into the Bot* bar.
M.PAINTED = {
  [130688] = "UI-AuctionFrame-Bid-TopLeft (painted title strip)",
  [130681] = "UI-AuctionFrame-Auction-Top (painted title strip)",
  [130683] = "AuctionFrame TopRight slice (painted title strip)",
  [130685] = "AuctionFrame BotLeft slice (painted bottom bar / plates)",
  [130678] = "AuctionFrame Bot slice (painted bottom bar / plates)",
}

-- Visible regions painting a known decorated file -> { { id, fileID, label }, ... }.
function M.paintedWarnings(model)
  local out = {}
  if not (model and model.regions) then return out end
  for _, rec in ipairs(model.regions) do
    if rec.visible == true and rec.type == "Texture" and M.PAINTED[rec.texture] then
      out[#out + 1] = { id = rec.id, fileID = rec.texture, label = M.PAINTED[rec.texture] }
    end
  end
  return out
end

return M
