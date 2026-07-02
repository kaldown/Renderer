# Research — art-aware dumps: can a dump convey PAINTED texture content? (2026-07-02)

> Research pass only — no code changed. Kickoff and fixtures: `exchange/art-aware-research/`
> (gitignored). Fixtures are two proven blind-spot cases from the GuildFoundAH fix session
> (2026-07-02): (1) sub-tabs parked on the painted title-bar strip of the backdrop art, invisible
> to the report; (2) painted button plates in `UI-AuctionFrame-*-BotRight` exposed as naked
> "empty slots", where even swapping the file for another plated one was undetectable (only a
> fileID changed).

## 0. TL;DR

| Direction | Verdict | Cost | Payoff |
|---|---|---|---|
| **D. fileID/path annotation + painted-chrome warning list** | **Feasible now, trivial** | ~½ day | Report stops being *silently* blind; agent knows where geometry-only reasoning is unsafe |
| **B. Painted-feature metadata DB** | **Feasible, best detection ROI** | 1–2 days + hours/window-family curation | Both fixture cases become *findings*, automatically |
| **A. Real-art SVG compositing** | **Feasible, easier than the kickoff assumed** (art already exists as PNGs on GitHub; no CASC/BLP work needed for Blizzard files) | 2–4 days + one schema addition (texcoords) | Screenshot-like reconstruction; catches uncurated cases by eye |
| **C. In-game pixel sampling** | **Impossible. Definitive.** | — | — (see §4; do not re-research) |

Recommended: **D → B → A as tiers of one `artdb` feature**, in that order. C is closed; a
pragmatic cousin (producer-triggered `TakeScreenshot()`) is noted in §4 but is out of scope for
the dump format itself.

## 1. What the pipeline actually carries today (verified)

Ground truth from code and from the fixture dump (`myorders-tabs-misaligned.dump.lua`, 3505
regions, loads and renders fine with today's tool):

- **Producer, Texture records** — `addon/Renderer.lua:100-105` captures exactly four extras:
  `texture` (`GetTexture()`), `atlas`, `vertexColor`, `drawLayer`. **It does NOT capture
  texcoords** (`GetTexCoord` is never called — the kickoff's "verify this" fails), nor the draw
  sub-level (`GetDrawLayer()`'s *second* return is discarded at `addon/Renderer.lua:105` — the
  call site keeps only the first value `guard()` hands back), nor blend mode.
- **In the 1.15.8 dump, `texture` is always a bare number** (fileID), e.g. `130688` =
  `UI-AuctionFrame-Bid-TopLeft`; there are 0 string paths and 0 texcoord fields in the whole
  3 MB file. Negative values (`-1236`, `-1158`, …) appear for runtime-generated textures
  (`SetPortraitTexture` portraits, `SetColorTexture` fills) — they are session-local handles
  with no extractable art. Addon-supplied files (e.g. GuildFoundAH's custom
  `Media/auctionframe-review-botright.blp`) would come through as path strings; none are present
  in this dump's state.
- **Consumer never surfaces the fileID.** `partRef()` (`tools/lib/checks.lua:36-43`) omits
  `texture`/`atlas`, so no report line (`tools/lib/report.lua:19-29`) and no SVG label can even
  mention which art a region paints. The fileID the dump *does* carry is dropped on the floor.
- **SVG draws textures as anonymous gray boxes** (`tools/lib/svg.lua:99-100`,
  fill `#aaaaaa` at 0.12 opacity) in **dump (DFS) order** (`tools/lib/svg.lua:84`), with no
  strata/level/drawLayer sort — fine for a wireframe, insufficient for compositing.
- **Schema gate**: `tools/lib/load.lua:63-64` accepts `meta.schema == 1` only. Unknown record
  fields are ignored by every consumer module (they read named fields off the record), so
  **additive fields keep schema 1** and remain backward compatible both ways — old tools on new
  dumps and new tools on old dumps (new checks degrade when fields are absent). This matches
  PROTOCOL.md §4's "absent, never wrong" contract.
- **Fixture confirms the blind spot end-to-end**: `lua5.1 tools/render.lua <fixture>` yields 4
  real findings (all legitimate text/frame issues) and **nothing** about
  `GFAHAuctionFrameBidTab1..3` (y 1024.5–1056.5) sitting inside the painted title band of
  `GFAHAuctionFrameTopLeft` (rect (0, 821.5) 256×256, ARTWORK, fileID 130688).

## 2. Direction A — real-art SVG compositing (host-side)

**Verdict: feasible, and materially cheaper than the kickoff assumed.** The kickoff's hard parts
(CASC extraction, BLP decoding, licensing of a local cache) mostly dissolve:

### 2.1 Getting the art (three routes, no CASC code required)

1. **Zero-install: [Gethe/wow-ui-textures](https://github.com/Gethe/wow-ui-textures)** — a
   public git mirror of Blizzard's interface textures **already converted to PNG** (README: "converted
   from their native .blp to .png via Blpc"), with a `classic` branch. Verified: the
   `AUCTIONFRAME/` folder on `classic` contains the full six-slice family
   (`UI-AUCTIONFRAME-BID-TOPLEFT.PNG`, `-BID-BOTRIGHT.PNG`, `-AUCTION-BOTRIGHT.PNG`, …). I
   downloaded the four fixture-relevant files and confirmed the painted features are plainly
   visible: three recessed plate slots along BotRight's bar, the title strip across TopLeft.
   A tools helper can fetch needed files on demand into a **gitignored local cache**.
2. **Fully local, user's own client: the login-screen console command `exportInterfaceFiles art`**
   (launch with `-console`, backtick at the glue screen). Exports every interface BLP to
   `<WoW>/BlizzardInterfaceArt/`. Works on the classic family (this is exactly how Gethe's
   repos are produced; `wow-ui-source` has a maintained `classic_era` branch). Caveats: not
   usable while logged in; freezes the client for minutes; ~GBs of disk. BLP→PNG then needs one
   converter: **Python Pillow reads all BLP2 variants natively**
   (`Image.open('x.blp').save('x.png')`) — verified against Pillow's format docs, and Pillow is
   a plain `pip install` on the macOS host.
3. **wow.export / CASCExplorer** — polished GUI extractors, but their release builds target
   Windows; on this project's macOS host they are the *fallback*, not the plan.

**fileID → path**: the dump carries numbers, the art caches are keyed by path. The
[wowdev/wow-listfile](https://github.com/wowdev/wow-listfile) community listfile maps
fileDataID→path; an `interface/`-only subset (a few MB) cached beside the art suffices. For the
curated painted-chrome DB (§3) no listfile is needed at all — it keys by fileID directly.
(Cross-check: 130688 ↔ `Interface\AuctionFrame\UI-AuctionFrame-Bid-TopLeft`, corroborated by
third-party addon source using that path.)

**Custom addon art is the easy case, not the hard one**: it already sits in the consuming
repo as `.blp` files (`GetTexture()` returns its path), and Pillow opens BLPs directly — no
extraction step at all.

**Licensing**: keep the cache local and **never commit it** (consistent with the existing
"never commit dumps or rendered artifacts" rule). Gethe's mirror has redistributed this art
publicly for a decade as community infrastructure, but Renderer shouldn't ship pixels — it
should ship *pointers* plus a fetch/convert helper. Route 2 (user's own client, Blizzard's own
export command) is the cleanest posture and needs no network.

### 2.2 Compositing mechanics in the lua5.1 consumer

No image decoding is needed in Lua. SVG can embed the cached PNGs **as-is**:

- `<image>` elements with base64 data URIs — base64 of raw file bytes is ~20 lines of pure
  Lua 5.1; `rsvg-convert` (already the optional PNG previewer) renders them fine. Dedupe via
  `<defs>`/`<use>` — one embed per unique (file, crop), since six-slice art repeats.
- **Texcoord cropping**: wrap the image in a nested `<svg x y w h viewBox="…">` whose viewBox is
  the crop rect in image pixels — clean, no clip-path math. Requires the new `texCoord` field
  (§5). Rotated/8-point non-axis-aligned texcoords: fall back to the gray box.
- **Draw order**: sort composited regions by (strata, frameLevel, drawLayer, drawSubLevel,
  dump order). Needs the new `drawSubLevel` field; without it, dump order within a layer is a
  good approximation (DFS visits regions in creation order per parent).
- **Tint/alpha**: `vertexColor` ≠ white → an SVG `feColorMatrix` multiply (or a translucent
  overlay rect as the cheap version); `alpha` → `opacity`. Blend modes (`ADD` etc., not yet
  captured) render approximately — acceptable; this is evidence, not proof.
- **Graceful degradation is structural**: compositing is an *additional* pass under
  `opts.art = <cacheDir>`; any missing file, negative fileID, or absent cache degrades that
  region (or the whole render) to today's wireframe. `render.lua:25-37`'s pipeline and the
  report contract don't change; consumers that never build an art cache see today's output
  byte-for-byte.

**Failure modes**: stale cache after a client patch (classic-era art is effectively frozen —
low risk); case-insensitive path mismatches vs. the Gethe repo's SHOUTING folder names (the
mirror is case-erratic — normalize on fetch, e.g. try exact, upper-dir, and case-insensitive
API listing); SVG bloat on 3–4k-region dumps (mitigate: composite only `--art` runs, dedupe
embeds, optionally restrict to a subtree id); fonts still render as SVG text, not WoW's
fonts.

**Effort**: 2–4 days consumer-side (art cache module + svg compositing + tests with tiny
synthetic PNGs), plus the §5 producer additions, plus a one-time ~15-minute art acquisition by
the user per client build.

## 3. Direction B — painted-feature metadata DB

**Verdict: feasible; the highest detection value per unit of work.** This is the only tier that
turns both fixture cases into *automatic findings* rather than something an agent must notice by
looking at a composite.

### 3.1 Data shape

New data module (e.g. `tools/lib/artdb.lua` or `tools/data/painted_chrome.lua`), keyed by
fileID, features in **texcoord (u,v) space** of the file (v measured from the top of the image;
the projector flips into WoW's Y-up screen space using the region rect + its texcoords):

```lua
return {
  [130688] = { -- Interface/AuctionFrame/UI-AuctionFrame-Bid-TopLeft
    file = "interface/auctionframe/ui-auctionframe-bid-topleft",
    features = {
      { kind = "title-strip", u = {0.05, 1.0}, v = {0.05, 0.27} },
      { kind = "inset-border", ... },
    },
    family = "AuctionFrame-TopLeft", -- swap-equivalence group
  },
  ...
}
```

Two new additive rules in `tools/lib/checks.lua` (projected features are plain rects, so they
reuse `lib/geom.lua` unchanged):

- **`paintedOverlap` (high)** — an interactive widget (`Button`, `CheckButton`, `EditBox`,
  `Slider`) rect intersects a projected painted feature above a fraction threshold →
  *"GFAHAuctionFrameBidTab1 sits on painted 'title-strip' of fileID 130688
  (UI-AuctionFrame-Bid-TopLeft)"*. Fixture case 1 becomes a finding.
- **`paintedExposed` (medium)** — a `plate`/`recess` feature not covered (≥ coverage fraction)
  by any visible widget rect → *"painted button plate exposed — art expects a Button here"*.
  Fixture case 2 becomes a finding. The `family` field additionally lets the report say
  *"Bid-BotRight and Auction-BotRight are the same plated family — swapping them changes
  nothing in the bar region"*, answering the "two plated files look identical" trap from tools
  output alone.

Both rules run only when a region's fileID is in the DB — zero effect on undumped/uncurated
frames, zero effect on the existing 56 tests' fixtures. Chrome classification
(`tools/lib/chrome.lua`) doesn't apply — these findings *are* about chrome, born classified.

### 3.2 Where feature rects come from (curation is evidence-based, not eyeballing)

- **Blizzard's own XML** ([Gethe/wow-ui-source](https://github.com/Gethe/wow-ui-source),
  `classic_era` branch, `Interface/AddOns/Blizzard_AuctionUI/Classic/Blizzard_AuctionUI.xml`):
  verified it gives exact widget parking — `BidCloseButton` 80×22 anchored BOTTOMRIGHT+(66,14),
  `BidBuyoutButton`/`BidBidButton` chained leftward — i.e. **plate rects fall out of where
  Blizzard parks its own widgets** over each slice, converted to texcoord space via the slice's
  declared size/anchors/texcoords in the same file.
- **The art itself**: measured `UI-AUCTIONFRAME-BID-TOPLEFT.PNG` — the painted title band spans
  rows ~13–70 of 256 (v ≈ 0.05–0.27). Projected through the fixture's slice rect
  (top at y 1077.5): screen y ≈ 1007.5–1064.5, which **fully contains the tab rects
  (y 1024.5–1056.5)** — the acceptance finding fires with margin.
- **Pixel-diff for equivalence groups**: Pillow diff of `BID-BOTRIGHT` vs `AUCTION-BOTRIGHT`
  (classic branch): zero difference outside rows 150–205, mean |Δ| ≈ 4.8/255 inside the bar
  band — "visually equivalent, both plated" is a measured fact, reproducible by a ~10-line
  optional helper script.

**Authoring cost**: ~1–2 hours per window family with the XML + PNG in hand. **Coverage
strategy**: curate on demand, starting with the AuctionFrame six-slice family (the proven
case); every uncurated file still gets the tier-D warning, so gaps are visible rather than
silent. **Staleness risk**: near-zero for classic era (frozen art, fileIDs stable); the DB
records the client build it was authored against.

## 4. Direction C — in-game pixel sampling: IMPOSSIBLE (do not re-research)

The WoW addon sandbox has **no render readback of any kind**. Specifically:

- No API returns the color of a rendered pixel: nothing like `ReadPixels`/`GetPixel` exists in
  the widget or C_* namespaces on any client, 1.15.8 included. Textures are write-only from
  Lua's perspective (you can set files/coords/colors; you can never sample composited output).
- No render-to-texture accessible to addons; no file IO to read anything back
  (SavedVariables is the only persistence, written by the client on logout/reload).
- Decisive external corroboration: the entire "pixel bot" ecosystem exists **because** of this
  asymmetry — addons *paint* encoded pixels on screen and an **out-of-process** program
  screenshots and decodes them. If addons could read pixels, that architecture would be
  pointless.

One pragmatic cousin exists, for the record (out of scope for the dump format): addons *can
call* `TakeScreenshot()`, which writes a real screenshot to `<WoW>/Screenshots/` on the host —
a `/uidump` variant could stamp a paired ground-truth image next to each dump, delivered via
the same read-only mount trick as SavedVariables. That is "automating the screenshot", not
pixel sampling; it does not make dumps art-aware, but it is the cheapest possible bridge when a
case falls outside tiers D/B/A. Worth a line in the future consumer-facing skill.

## 5. Direction D — cheap fallback tier (and the producer additions everything shares)

**Verdict: trivial and should ship first.**

Consumer (~half day):
- `partRef()` (`tools/lib/checks.lua:36-43`) carries `texture` + `atlas`; `partLine()`
  (`tools/lib/report.lua:19-29`) prints `tex=130688`; the SVG `<title>` tooltip includes it.
- A minimal known-painted-chrome fileID list (the DB of §3 without feature rects yet) drives a
  report footer: *"N regions paint known decorated chrome (fileIDs …) — geometry-only
  reasoning is unsafe in their bounds; demand a screenshot or an art-aware render."* That
  single warning would have redirected both GuildFoundAH sessions immediately.

Producer (same PR, additive, schema stays 1 per §1):
- `texCoord` — `GetTexCoord()` 8 values (store 4 `{l,r,t,b}` when axis-aligned, else 8);
- `drawSubLevel` — keep `GetDrawLayer()`'s second return;
- `blendMode` — `GetBlendMode()`;
- `atlasInfo` — when `GetAtlas()` is set, resolve `C_Texture.GetAtlasInfo(atlas)` at dump time
  (file + texcoords), pcall-guarded like everything else (`addon/Renderer.lua:29-35`).

Old dumps keep working (new fields absent → tier D prints what it has; A/B degrade per region).

## 6. Recommended approach — one feature, three tiers

**Tier 0 = D (now):** fileID surfacing + painted-chrome warning + producer texcoord/sublevel
fields. Touches `addon/Renderer.lua`, `tools/lib/checks.lua`, `tools/lib/report.lua`,
`tools/lib/svg.lua` (tooltip only), PROTOCOL.md §4 tables. New: warning list data file.

**Tier 1 = B (next):** `artdb` feature rects + `paintedOverlap`/`paintedExposed` rules +
family equivalence notes. Touches `tools/lib/checks.lua` (two rules), `tools/lib/report.lua`
(two metric formats), new `tools/lib/artdb.lua` + data file, tests. Curate the AuctionFrame
six-slice family from the classic_era XML + Gethe PNGs.

**Tier 2 = A (when wanted):** gitignored art cache (fetch-from-Gethe helper + optional
`exportInterfaceFiles`+Pillow local path + interface-subset listfile) and `--art` SVG
compositing with draw-order sort, texcoord crops, tint/alpha. Touches `tools/lib/svg.lua`, new
`tools/lib/artcache.lua`, optional `tools/blp2png.py`.

Rationale for the order: D removes *silent* blindness for every consumer instantly; B converts
the two proven failure classes into findings (the actual ask); A is the widest net but the most
moving parts, and B's DB work (fileIDs, texcoords, features) is exactly the metadata A also
needs — nothing is thrown away.

## 7. Validation plan (acceptance = the two fixtures)

Repo rule "never commit dumps" holds: unit fixtures are small synthetic dumps replicating the
real numbers; the 3 MB real dump (gitignored in `exchange/art-aware-research/`) is the manual
end-to-end check.

1. **Case 1 — widget on painted chrome.** Unit: synthetic dump with the real geometry — root
   (0,630.5) 832×447; Texture fileID 130688 at (0,821.5) 256×256 ARTWORK; three Buttons at the
   real tab rects (y 1024.5, h 32; selected variant y 1028.5) — DB carries title-strip
   v={0.05,0.27} → assert one `paintedOverlap` per tab; move the tabs below y≈1000 → assert
   silence. E2E: run `tools/render.lua` on the real fixture dump; the report must contain a
   `paintedOverlap` naming `GFAHAuctionFrameBidTab1..3` and fileID 130688 (and/or 130681/130683
   for the strip's Top/TopRight continuation), while today's 4 real findings and the suppressed
   count stay unchanged.
2. **Case 2 — exposed plates / plated-file equivalence.** Unit: synthetic dump with a Texture
   carrying the Bid-BotRight fileID and its real rect, plate features from the curated DB, and
   (variant a) no widgets over the plates → assert `paintedExposed` per plate; (variant b)
   Blizzard-geometry buttons covering them (from the classic_era XML: 80×22 at
   BOTTOMRIGHT+(66,14) and chained) → assert silence. Equivalence: swapping the fileID to
   Auction-BotRight's must produce the *same* findings plus the family note — that IS the
   "demonstrable from tools output alone" requirement. The measured Pillow diff (§3.2) is the
   documented evidence backing the family grouping.
3. **Regression:** all 56 existing tests green; wireframe SVG byte-identical when no art
   options are used; old (pre-texCoord) dumps load and render identically.
4. **Tier A (when built):** composite the real fixture dump and eyeball against
   `myorders-tabs-misaligned.png` once — a human calibration step, not a CI assertion.

## 8. Limitations that WILL remain (feed these to the consumer-facing skill)

- **In-game pixel truth is unobtainable, period** (§4). Renderer can say *"art paints a plate
  here"* and *"your widget sits on a painted strip"*; it can never say *"and here is what your
  screen actually shows"*. Final visual sign-off on anything shader-, blend-, font-, or
  animation-dependent still needs a human screenshot (or the `TakeScreenshot()` bridge).
- **B only knows what's curated.** An uncurated decorated file yields, at best, tier D's
  "unsafe zone" warning. Silence about painted content is never proof of blankness.
- **Dynamic textures are opaque forever**: portraits (`SetPortraitTexture`), color fills,
  render-target-ish negative fileIDs — no file exists to fetch. The composite draws
  placeholders.
- **A is a reconstruction, not the engine**: fonts substitute, blend modes approximate,
  masks/desaturation (not captured) are ignored, and occlusion by frames *outside the dumped
  subtree* is invisible by construction. Treat composites as strong evidence, never as proof.
- **Old dumps** (pre-texCoord/subLevel) degrade: features project through full-file coords
  (fine for the six-slice family, wrong for atlas-cropped regions), draw order is approximate.
- **Art cache freshness** is the user's job after client patches (classic era: essentially
  never).
- **Verification asymmetry stands**: a fix that *moves geometry* is verifiable by re-dump
  (proven, keep); a fix that *changes art content* (fixture case 2's custom skin) is verifiable
  only as "fileID/path changed + the new file's pixels look right on the host" — the last step
  is host-side image reading, not dump logic.

## Sources

- [Gethe/wow-ui-textures](https://github.com/Gethe/wow-ui-textures) — PNG mirror of interface art; branches incl. `classic` (AUCTIONFRAME folder verified via GitHub API).
- [Gethe/wow-ui-source](https://github.com/Gethe/wow-ui-source) — `classic_era` branch; `Blizzard_AuctionUI/Classic/Blizzard_AuctionUI.xml` fetched and quoted in §3.2.
- [Gethe/InterfaceExport](https://github.com/Gethe/InterfaceExport) — the export tooling behind those mirrors.
- [Pillow image file formats](https://pillow.readthedocs.io/en/stable/handbook/image-file-formats.html) — BLP: "supports reading … all types of BLP2 images", and BLP writing.
- [wowdev/wow-listfile](https://github.com/wowdev/wow-listfile) — community fileDataID→path listfile (CSV downloads).
- [Warcraft Wiki — Viewing Blizzard's interface code](https://warcraft.wiki.gg/wiki/Viewing_Blizzard's_interface_code) and [AddOn Studio — Extracting WoW user interface files](https://addonstudio.org/wiki/WoW:Extracting_WoW_user_interface_files) — `-console` + `exportInterfaceFiles code|art`, glue-screen-only, output folders.
- [WoWInterface — exporting/altering Classic interface art](https://www.wowinterface.com/forums/archive/index.php/t-57655.html) — export works on the classic family.
- [Kruithne/wow.export](https://github.com/Kruithne/wow.export) — GUI CASC exporter (retail+classic; Windows releases).
- [WoW-Game-Data-To-Pixel-To-Application](https://github.com/ItsJustMeChris/WoW-Game-Data-To-Pixel-To-Application) and [pixel-bot write-up](http://www.codesin.net/post/wowbot/) — the write-only-pixels asymmetry underpinning §4's impossibility verdict.
- Local measurements (this pass): fixture dump grep/render output; PNG band measurement and Bid-vs-Auction BotRight Pillow diff (`meanAbsDiff` 0 outside rows 150–205, ≈4.8/255 inside).
