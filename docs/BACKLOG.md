# Renderer — Backlog

Status after Phase 1 (2026-07-01): producer addon + consumer (SVG + six checks) shipped, **36 tests
green**, validated end-to-end on a real **1.4 MB `GFAHAuctionFrame`** dump. This backlog captures what
that first real dump revealed and what to build next. Work roughly top-down; brainstorm P1 before coding.

## ~~P1 — Noise filtering~~ ✅ DONE (2026-07-01)

Shipped: geometry-first chrome suppression (`tools/lib/chrome.lua` `classify`) + diagnostic
`detail` on every finding + a real/suppressed report split (`--all` reveals chrome with its numeric
basis) + muted SVG color for suppressed collisions. Suppressors: `smallOverflow`, `namedChromeAtEdge`
(outOfBounds); `containment`, `textOverTexture`, `decorativeLayer`, `buttonState`, `abuttingTabs`
(siblingOverlap). Names may only demote *with* geometric evidence; nothing is ever deleted
(`suppressedBy == nil` means real). Fixture `tools/tests/fixtures/chrome.lua` reproduces every
pattern + one genuine bug; `chrome_spec` asserts suppression while the real bug and every `broken.lua`
finding stay real. The suppression rules and thresholds are documented in `PROTOCOL.md` §5.

## P1 — The real bug found (chase once noise is filtered)

Browse result rows show **truncated item names** ("Notched Shortsword", "Sturdy Quarterstaff",
"Ancestral Woollies", "Bloodspattered Sabatons") AND **Name overlapping Level** on the same rows
(`GFAHBrowseButtonNName` vs `GFAHBrowseButtonNLevel`). Hypothesis: the **item-Name column is too
narrow**, so long names clip and collide with the Level field. Next: grep those ids in the GuildFound AH
source, confirm the column width/anchor, propose the fix, verify with a fresh dump.

## P2 — Art-aware dumps (researched 2026-07-02, ready to build)

Dumps record WHERE regions are, never WHAT their art paints — proven blind to "widget on painted
chrome" and "painted pseudo-widgets" (fixtures in `exchange/art-aware-research/`). Research doc
with verdicts, tiered plan (D: fileID surfacing + painted-chrome warnings → B: painted-feature DB
with `paintedOverlap`/`paintedExposed` rules → A: real-art SVG compositing from a local PNG cache;
C/in-game pixel sampling is proven impossible), acceptance tests on the two fixtures, and the
limitations that remain: **`docs/research-art-aware-dumps.md`**.

Tier 0 shipped (2026-07-02): fileID/atlas surfaced on finding parts + SVG tooltips; painted-chrome
warning block (`tools/lib/artdb.lua`); producer captures `texCoord`/`drawSubLevel`/`blendMode`/
`atlasInfo` (schema still 1). Also: PROTOCOL.md moved into `tools/` (self-contained consumer
copies, quickstart §0, transpose §3.1, SVG legend §5.1, limits §5.2). Remaining: Tier 1
(painted-feature DB + `paintedOverlap`/`paintedExposed` rules), Tier 2 (art-cache SVG compositing).

## P2 — Scale & ergonomics

- The `GFAHAuctionFrame` subtree is **>4000 regions and hit the `maxRegions` cap** (`meta.caps.truncated
  = true`). Options: raise the cap, and/or support **dumping a sub-frame** (e.g. one `GFAHBrowseButton`)
  for focused hunts. `PriceWidgetMoneyFrame` alone spawns ~270 regions.
- SVG readability at ~4000 regions is dense. Consider a **findings-only / visible-only** render mode and
  decluttered labels.
- Optional: `render.lua` reads a default dump path from an env var (e.g. `RENDERER_DUMP`) so the mounted
  SavedVariables path needn't be typed each run.

## P3 — Polish

- Confirm `IsTruncated` / `DoesClipChildren` / `GetAtlas` behavior on the real 1.15.8 client (all are
  pcall-guarded; verify they return useful values rather than nil).
- ~~README: add a short "reading the report — chrome vs. real bug" section.~~ Covered by `PROTOCOL.md` §5 (2026-07-01).

## Deferred — Phase 2

Offline Lua-shim linter (fake WoW API, compute rects with no client) for instant feedback while coding —
larger and approximate; calibrate against Phase-1 dumps. See `docs/design.md` §Build phases.
