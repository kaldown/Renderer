# Renderer protocol — debugging WoW addon UI from geometry, not screenshots

> **This is the canonical contract** between the Renderer tool and any addon repo that uses it.
> If you are an assistant session in another addon repo, this one file is everything you need.
> Installing the addon and developing the tool itself live in [the Renderer repo's README.md](../README.md).

## 0. Quickstart — you have `ui-dump.lua` and this `tools/` folder

You are (probably) an assistant session in an addon repo, handed two drops in a gitignored
`tmp/`: `tmp/ui-dump.lua` (a geometry dump from the running game) and `tmp/render/` (a copy of
this folder). Everything you need is here — this file is the manual. The 60-second loop:

```bash
lua5.1 tmp/render/render.lua tmp/ui-dump.lua   # report on stdout + ui-dump.svg + ui-dump.report.txt
```

1. Read the report (anatomy: §5). Trust `[REAL]` findings; designed chrome is auto-suppressed.
2. Open the SVG wireframe (legend: §5.1) to see where each finding sits.
3. Map each finding's region ids to the addon source (grep the id; rules: §6) and fix the source.
4. Have the player produce a FRESH dump of the same UI state (§2, §3) and re-render to verify.
   Never verify a layout fix by re-reading code — and never edit a dump by hand.

Heed the painted-chrome warning if the report prints one: geometry cannot see what art paints
(§5.2). When a question is about pixels rather than rectangles, demand a screenshot.

## 1. Purpose

WoW's engine resolves every anchor, template, and data-driven size into concrete rectangles at
runtime; `frame:GetRect()` returns that resolved geometry. Renderer exports those rectangles from
the running game (**producer** — an in-game addon) and turns them into an SVG wireframe plus a
ranked issue report (**consumer** — a standalone script). The dump is exact alignment truth, so an
assistant can find and verify layout bugs — overlaps, overflow, truncation, off-screen — **without
anyone taking a screenshot**. Geometry dumps are ground truth; screenshots are never required.

## 2. The protocol loop

Two actors: the **player** (human at the game client) and the **assistant** (AI session working in
the addon repo being debugged).

1. **Player** reproduces the *exact* broken UI state in game (the precise tab/mode/data).
2. **Player** runs `/uidump <FrameName>` — e.g. `/uidump GFAHAuctionFrame`. Bare `/uidump` opens a
   picker popup (visible top-level frames, a "UIParent — everything" row, and a type-any-name
   field) for when the frame name is unknown.
3. **Player** delivers the dump to the repo's `tmp/` (see §3 — copy box, or SavedVariables file
   after `/reload`).
4. **Assistant** renders it:

   ```bash
   lua5.1 tmp/render/render.lua tmp/ui-dump.lua
   ```

   This prints the report and writes `tmp/ui-dump.svg` + `tmp/ui-dump.report.txt` beside the dump.
   (`--all` anywhere on the line also reveals suppressed chrome, §5. `render.lua -` reads a dump
   from stdin and prints the report only.)
5. **Assistant** reads the report + SVG (§5), maps each `[REAL]` finding's region ids back to the
   addon source as `file:line`, and fixes the source.
6. **Assistant** asks the player for a **fresh dump** of the same UI state and re-renders to verify
   the fix. Never verify a layout fix by re-reading code.

## 3. Delivery contract

The consuming repo's gitignored `tmp/` receives exactly **two drops** (both from the human):

| Drop | What it is |
|------|-----------|
| `tmp/ui-dump.lua` | The dump. Either the in-game copy-box paste (a `return {…}` Lua chunk) **or** the raw SavedVariables file `WTF/Account/<ACCOUNT>/SavedVariables/Renderer.lua` (a `RendererDB = {…}` assignment). The consumer loads both forms as-is. |
| `tmp/render/` | A copy of the Renderer repo's `tools/` folder (version-locked to the dump). `render.lua` is **not** a standalone file — it requires the `lib/*.lua` modules beside it, so the drop is the folder, never a lone script. Includes this PROTOCOL.md — the manual travels with the tool. |

Rules:

- **One dump = one UI state.** Re-dump after every `/reload` or code change.
- **Never hand-edit a dump** — the consumer executes it as (sandboxed, empty-environment) Lua.
- The in-game copy box is only offered up to **100 KB**; larger dumps must travel as the
  SavedVariables file. WoW flushes SavedVariables to disk **only on `/reload` or logout** — the
  addon reminds the player after every dump.
- The consumer needs **`lua5.1` only** — no game files, no libraries, no luarocks.

### 3.1 Transposing the dump out of the game (step by step)

1. In game, reproduce the exact broken UI state, then `/uidump <FrameName>`.
2. `/reload` (or log out). WoW writes SavedVariables to disk **only** then.
3. Copy the file — do not open or edit it:
   `<WoW>/_classic_era_/WTF/Account/<ACCOUNT>/SavedVariables/Renderer.lua`
   → the consuming repo's `tmp/ui-dump.lua`. (Small dumps may travel via the in-game copy box
   instead — paste the whole box verbatim.)
4. Mounted/shared-folder gotcha (virtiofs & friends): directory listings can be **stale** — a
   fresh file may not show up in `ls`. Always open the file by its exact path; never conclude
   it is missing from a listing alone.

## 4. Dump schema (version 1)

Top level: `{ meta = {…}, regions = { <record>, … } }` — a **flat array** of region records (one
per line, greppable), linked by `parent` ids rather than nesting. Serialization is deterministic
(sorted keys, `%.14g` numbers); non-finite numbers are omitted.

**Coordinate space.** All `x, y, w, h` are **UIParent units**: raw `GetRect()` values multiplied by
`region:GetEffectiveScale() / UIParent:GetEffectiveScale()`. Origin is **bottom-left, Y-up** —
`x, y` is a rect's *left-bottom* corner (WoW convention). The SVG renderer flips Y into SVG's
top-left Y-down space; the *report* always speaks WoW coordinates.

**Region ids** (how findings map back to source):

- Named region → its `GetName()`, e.g. `GFAHBrowseButton2Name`.
- Anonymous with a parent key → `<parentId>.<parentKey>`, e.g. `GFAHAuctionFrame.ScrollBar`.
- Otherwise → `<parentId>.<ObjectType>#<n>` (per-parent, per-type counter), e.g.
  `GFAHAuctionFrame.ScrollBar.FontString#2`.

### `meta` — dump header

| Field | Presence | Meaning |
|-------|----------|---------|
| `schema` | always | Schema version. This document describes **1**. |
| `root` | always | Id of the dumped root region. |
| `addon` | always | `{ name = "Renderer", version? }` — producer identity. |
| `caps` | always | `{ maxDepth = 40, maxRegions = 4000, truncated }`. `truncated = true` means a cap was hit and the dump is **incomplete** — dump a sub-frame instead. |
| `generatedAt` | optional | `"YYYY-MM-DD HH:MM:SS"`, client local time. |
| `build` | optional | `{ version, build, interface }` from `GetBuildInfo()`. |
| `screen` | optional | `{ w, h }` physical screen size. |
| `uiParentScale` | optional | `UIParent:GetEffectiveScale()`. |
| `uiParent` | optional | `{ w, h }` — the coordinate canvas all rects live in. |

### Region record — common fields (every record)

| Field | Presence | Meaning |
|-------|----------|---------|
| `id` | always | Unique id (scheme above). |
| `type` | always | `GetObjectType()` — `"Frame"`, `"Button"`, `"FontString"`, `"Texture"`, … (`"Object"` if unavailable). |
| `parent` | absent on root | Id of the parent record. |
| `parentKey` | optional | Key under which the region hangs on its parent. |
| `name` | optional | `GetName()` (equals `id` when present). |
| `x, y, w, h` | optional | Engine-resolved rect in UIParent units (absent when the region has no rect yet). |
| `shown` | always | `IsShown()` — *would* be visible if all ancestors were shown. |
| `visible` | always | `IsVisible()` — actually rendered right now. |
| `alpha` | optional | `GetAlpha()`. |

### FontString extras

| Field | Meaning |
|-------|---------|
| `text` | `GetText()`. |
| `stringWidth` | `GetStringWidth()` — the text's full un-clipped width; compare with `w`. |
| `truncated` | `IsTruncated()` — the engine says the text is cut off. |
| `justifyH`, `justifyV` | Text alignment. |
| `font` | `{ path, size, flags }`. |
| `drawLayer` | `GetDrawLayer()` — `BACKGROUND`/`BORDER`/`ARTWORK`/`OVERLAY`/`HIGHLIGHT`. |

### Texture extras

| Field | Meaning |
|-------|---------|
| `texture` | `GetTexture()` — file path or fileID. |
| `atlas` | `GetAtlas()`. |
| `vertexColor` | `{ r, g, b, a }`. |
| `drawLayer` | As above. |
| `texCoord` | Crop within the file. Axis-aligned: `{ l, r, t, b }`; rotated/skewed: 8 raw coords `{ULx,ULy,LLx,LLy,URx,URy,LRx,LRy}`. **Absent = whole file.** |
| `drawSubLevel` | `GetDrawLayer()` second return — ordering within the draw layer. |
| `blendMode` | `GetBlendMode()` — e.g. `BLEND`, `ADD`. |
| `atlasInfo` | Resolved `C_Texture.GetAtlasInfo(atlas)`: `{ file, l, r, t, b }`. |

### Frame-like extras (any type that is not FontString/Texture)

| Field | Meaning |
|-------|---------|
| `strata` | `GetFrameStrata()`. |
| `level` | `GetFrameLevel()` — sibling stacking order. |
| `clipsChildren` | `DoesClipChildren()` — children poking past this frame get visually cut. |

Every producer API call is pcall-guarded: a field whose API is missing on that client version is
simply **absent**, never wrong.

## 5. Reading the report

Severities rank findings (`high` > `medium` > `low`); rules:

| Rule | Severity | Meaning |
|------|----------|---------|
| `childOverflow` | high | A visible region pokes past a clipping ancestor (will be visually cut off). |
| `siblingOverlap` | high | Two visible siblings (same parent, same frame level) overlap. |
| `outOfBounds` | high | A visible region escapes the dumped root frame. |
| `truncation` | medium | A FontString is truncated (`truncated` flag, or `stringWidth` exceeds its box). |
| `zeroSize` | medium | A region is visible but has zero width or height. |
| `offscreen` | low | A region sits entirely past a screen edge. |

Each finding is a self-contained diagnostic block — header `[REAL]` or `[chrome: <reason>]`, one
line per participating region, a rule-specific metrics line, and an `ids:` line:

```
[REAL] siblingOverlap (HIGH): GFAHBrowseButton2Name overlaps GFAHBrowseButton2Level
  GFAHBrowseButton2Name : FontString parent=GFAHBrowseButton2 layer=BACKGROUND rect=(238,898.54 110x32) text="Notched Shortsword" strW=125.81
  GFAHBrowseButton2Level : FontString parent=GFAHBrowseButton2 layer=BACKGROUND rect=(340,898.54 42x32) text="10" strW=15.32
  overlap=(340,898.54 8x32) area=256 | sameLevel=true sameLayer=true | containment=none
  ids: GFAHBrowseButton2Name, GFAHBrowseButton2Level
```

### Designed chrome vs. real bugs

A full Blizzard-templated frame produces hundreds of *designed* overlaps (close buttons, tabs,
backdrop corners, backgrounds behind children). The consumer classifies each finding and **hides
chrome by default**, printing `N finding(s) suppressed as chrome - run with --all to see them`.
Nothing is deleted — a suppressed finding carries a `suppressedBy` reason and reappears under
`--all` with the numeric basis for its demotion. Two safety principles: the primary signal is
always **geometric**, and a Blizzard **name** convention may only demote *together with* geometric
evidence.

| Reason | On rule | Fires when |
|--------|---------|-----------|
| `smallOverflow` | outOfBounds | Escapes the root by ≤ `edgeMargin` (8 px) — decorative edge. |
| `namedChromeAtEdge` | outOfBounds | Straddles the root edge **and** its (or its parent's) name is a chrome convention (`CloseButton`, `Tab#`, corner pieces). |
| `containment` | siblingOverlap | One rect fully contains the other (background behind children). |
| `textOverTexture` | siblingOverlap | FontString over a Texture (label-over-art; can't hide text-vs-text bugs). |
| `decorativeLayer` | siblingOverlap | A Texture on the `BACKGROUND`/`BORDER` draw layer. |
| `buttonState` | siblingOverlap | Both are button state textures (`Normal`/`Highlight`/`Pushed`/`Disabled`/`Checked`) overlapping ≥ `stateOverlapFrac` (0.6) of the smaller. |
| `abuttingTabs` | siblingOverlap | Both named `Tab#`, overlap ≤ `tabSliverFrac` (0.25) of the smaller. |
| `sliverAbutment` | siblingOverlap | Geometry only: overlap ≤ `sliverFrac` (0.12) of the smaller region — designed adjacency (sort headers, paging buttons). |

Thresholds are calibrated so a genuine too-narrow-column collision (~19% overlap on the real-world
test case) survives while designed slivers (≤9%) demote. In the SVG, real collisions are red
(`#ff4040`), suppressed ones muted gold (`#c8a24a`); if a region is in both, red wins.

### 5.1 Reading the SVG wireframe

The SVG is a Y-flipped wireframe of every visible region (WoW is Y-up, SVG is Y-down; the
*report* always speaks WoW coordinates). Hover any box: its tooltip is the region id (plus
`tex=<fileID>` for textures). Colors:

| Color | Meaning |
|-------|---------|
| red `#ff4040` | region in a REAL collision finding (childOverflow / siblingOverlap / outOfBounds) |
| muted gold `#c8a24a` | region only in SUPPRESSED (designed-chrome) collisions |
| blue `#88ccff` outline + text | FontString (its real text is drawn) |
| green `#66aa66` outline | frame-like region (Frame, Button, ...) |
| gray `#aaaaaa` translucent | Texture — a labeled box; the dump has no pixels (§5.2) |

To view as PNG (optional, for humans): `rsvg-convert -o out.png tmp/ui-dump.svg`.

### 5.2 What dumps cannot prove (painted art is invisible)

A dump records WHERE regions are, never WHAT their texture files paint. Blizzard chrome often
paints pseudo-widgets INTO the art — window title strips, recessed button plates, inset borders.
Geometry sees an empty band where the art paints a title bar; it sees "no widget" where the art
paints an empty button slot. Two hard consequences:

- A widget can sit ON painted chrome (e.g. tabs across a painted title strip) with a clean
  report. The report prints `WARNING: painted-chrome art present` when a visible region paints
  a *known* decorated file — inside those bounds, geometry-only reasoning is unsafe.
- Art-content changes (swapping one texture file for another) are invisible beyond a changed
  fileID/path in the dump. Verifying how art LOOKS needs pixels: read the addon's own BLP/PNG
  files on the host, or demand a screenshot of the exact state.

Rule of thumb: geometry bugs move rectangles between dumps; art bugs don't. If a fix changes
only pixels, do not claim visual verification from a dump.
Background & roadmap: `docs/research-art-aware-dumps.md` in the Renderer repo.

## 6. Assistant rules

- `GetRect()` is **ground truth** — never infer geometry by reading Lua/XML source. Resolved
  layout exists only in the running client. **No dump → ask for one; don't guess.**
- Always run the consumer and reason from the **report + SVG**, not from the raw dump table.
- `shown = false` / `visible = false` regions are excluded from overlap checks (created but
  invisible); they still appear in the dump for completeness.
- Trust the `[REAL]` findings first; run `--all` only to sanity-check that a real bug wasn't
  demoted. If chrome leaks into `[REAL]` on a new frame, tune thresholds
  (`chrome.classify(findings, model, opts)` accepts `edgeMargin`, `stateOverlapFrac`,
  `tabSliverFrac`, `sliverFrac`) — never silently ignore a finding.
- Map every finding to source: grep the region **id** (or its `parentKey` tail for anonymous ids)
  in the target addon's code; report as `file:line`.
- If `meta.caps.truncated = true`, the dump is incomplete — ask for a sub-frame dump.
- **Verify fixes only with a fresh dump** of the same UI state.

## 7. Player rules

- Reproduce the exact broken state **before** `/uidump` — the dump captures one instant.
- Paste the whole copy box, or copy the SavedVariables file (after `/reload`!) into `tmp/`.
- **Never edit a dump by hand.**
- Re-dump after every fix attempt, `/reload`, or UI-state change.

## 8. Index stanza — paste into a consuming addon's CLAUDE.md

Copy the block below verbatim into the consuming repo's CLAUDE.md (dev-workflow section). It is
deliberately minimal and self-contained — details live only in this file, so the stanza never needs
re-pasting when details change.

```markdown
## UI debugging — Renderer protocol (no screenshots)

Never infer UI geometry by reading Lua/XML — resolved layout exists only in the running client.
For any layout issue (overlap, overflow, truncation, misalignment):
1. Ask the player to reproduce the exact broken UI state in-game and run `/uidump <FrameName>`
   (bare `/uidump` opens a frame picker; then `/reload` to flush SavedVariables to disk).
2. Expect two drops in this repo's gitignored `tmp/`: `tmp/ui-dump.lua` (the dump — pasted
   copy-box text or the raw SavedVariables `Renderer.lua`; both load) and `tmp/render/`
   (a copy of the Renderer repo's `tools/` folder — self-contained, `lib/` beside `render.lua`).
3. **Read `tmp/render/PROTOCOL.md` first** — the full manual travels in that folder (quickstart,
   delivery, report & SVG anatomy, limits of geometry). Then:
   `lua5.1 tmp/render/render.lua tmp/ui-dump.lua`
4. Reason only from the report + SVG; trust `[REAL]` findings (designed chrome is
   auto-suppressed; `--all` reveals it); heed painted-chrome warnings.
5. After a fix, verify with a FRESH dump — never by re-reading code.
```

## 9. Versioning policy

The schema version lives in the dump header (`meta.schema`); this document describes **schema 1**.
The consumer **refuses** any other version (`unsupported schema: expected 1, got X`, exit 2) — no
silent misreads. Version skew cannot happen if §3 is followed: the dump and the `tools/` copy are
dropped **together**, so they always match. When the schema changes, this file and the tool change
together in the Renderer repo; the index stanza stays valid as long as the loop itself is stable.
