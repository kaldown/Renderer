# Renderer — WoW UI Geometry Dump & Render Tool — Design Spec

> **Historical** — the original design rationale (2026-07-01), kept for the "why". The canonical
> usage contract & dump schema now live in [/PROTOCOL.md](../PROTOCOL.md), which supersedes the
> usage/schema prose here wherever the two differ. The as-built tool also resolved this document's
> open decisions: slash `/uidump`, SavedVariables key `RendererDB`, explicit-frame-name root with a
> picker for bare `/uidump`, flat `{ meta, regions }` dump shape, and hybrid name/parentKey/typed
> ids — all described in PROTOCOL.md §4.

## Problem

While developing/debugging WoW addon UIs, misaligned layouts (overlaps, overflow past the frame,
truncated text) are frequent and currently only diagnosable by a human taking a screenshot and
handing it to the assistant. We want the assistant to "see" how a WoW addon UI actually renders —
as faithfully as possible — **without manual screenshots**, and to render it so the human can also check.

## Key insight (why this works)

There is **no accurate offline renderer** for WoW UI — the engine is proprietary. But the bugs we
care about are **geometry / anchor-math** bugs, not pixel-shading bugs, and geometry is exactly
recoverable at runtime: `frame:GetRect()` returns the **engine's own computed rectangle** *after*
every Blizzard template, anchor, loop, and data-driven size has resolved. Exporting those rectangles
gives **pixel-faithful alignment truth** — the only fidelity loss is that textures become labeled
boxes instead of real art, which does not matter for alignment.

## Architecture — TWO halves in TWO runtimes (this is the core mental model)

The tool is deliberately split. Neither half alone is the tool.

### Half 1 — Producer: an in-game **addon** (Lua, runs inside WoW)

- This half genuinely **is an addon** and genuinely **requires the WoW client**. It is the *only* way
  to read live geometry: a running frame's resolved rect exists only in-process inside the client, and
  the only code that can run there is an addon.
- Job: recursively walk a frame subtree and serialize each region's numbers to a text dump.
- It is the **bridge** that makes Half 2 possible without any game access — it reaches into the
  running client and hands out bare numbers.

### Half 2 — Consumer: a standalone **script** (Lua, runs anywhere — NOT an addon)

- Pure text-in → text-out. No WoW APIs. Runs on the dev machine / in the assistant's sandbox
  (`lua5.1` confirmed present there). This half is *not* an addon — the human's instinct is correct.
- Job: read the dump, emit an **SVG wireframe** + a **collision/overflow/truncation report**.

**Why one repo:** the repo `Renderer` holds both — `addon/` (Lua, ships to `Interface/AddOns/`) and
`tools/` (a Lua script, dev-only). Normal shape: many addons ship helper scripts alongside the addon.

**Access clarification (resolves the "do you need game files?" confusion):** The *consumer/assistant*
needs **no** game files — the addon already extracted everything. The *tool* needs an in-game
component because live geometry is only readable in-process. The addon exists **precisely so that**
the consumer never needs game access. Both facts are true at once.

## Language decision — Lua for BOTH halves

- Addon half must be Lua (it runs in WoW).
- Consumer half is **also Lua** (not Python): `lua5.1` runs in the sandbox, and the dump is a **native
  Lua table**, so the consumer `loadstring`s it with **zero parsing**. One language, no wart. SVG is
  just string output — no libraries needed. Python is explicitly dropped.

## Non-goals

- Not a pixel-accurate art renderer (textures render as labeled boxes).
- Not a fully-offline layout engine (a WoW-API shim that fakes `CreateFrame`/anchor-solving is a big,
  still-*approximate* undertaking — deferred to a possible Phase 2).
- Not GFAH-specific. The tool is **generic**: dump any frame subtree of any addon by name.

## Component detail

### Producer addon (`Renderer` addon, Classic Era 1.15.x first, version-agnostic where cheap)

- APIs used exist across versions: `GetRect`, `GetPoint`, `GetObjectType`, `GetChildren`,
  `GetRegions`, `GetEffectiveScale`. Use bare `GetAddOnMetadata` (Era-correct).
- **Slash command:** `/uidump [FrameName]` — dumps the named frame's subtree; no arg → a configurable
  default root (e.g. `GFAHAuctionFrame`, or `UIParent` for everything).
- **Output = a native Lua table** (SavedVariables-compatible): a **flat array of region records**,
  each `{ name, objectType, parent, parentKey, x, y, w, h, isShown, isVisible, alpha, strata, level,
  clipsChildren, ... }`, plus a header record (schema version, screen res, UIParent effective scale,
  root frame, timestamp, addon+build). Flat array (not deep nesting) keeps it compact to paste and
  trivial to load; `parent` names let the consumer reconstruct the tree.
  - **rect normalized to UIParent's coordinate space**: multiply each frame's own coords by
    `GetEffectiveScale()/UIParent:GetEffectiveScale()` so all regions compare apples-to-apples.
  - FontString extras: `GetText()`, `GetStringWidth()`, **`IsTruncated()`**, `GetJustifyH/V`, font.
  - Texture extras: `GetTexture()`/atlas, `GetVertexColor()`, draw layer.
- **Handoff UX:** end by opening a **selectable, pre-focused multiline EditBox** popup emitting the
  table in `return { … }` form (so the consumer `loadstring`s it directly) — Ctrl-A / Ctrl-C, no file
  hunting. Also persist to `SavedVariables` (global-assignment form) as a backup / for volume-mount reads.
- Guard traversal against cycles; cap depth and region count.

### Consumer script (`tools/render.lua`, run with `lua5.1`)

- **Input:** a dump (file path, or the pasted `return {…}` table). `loadstring` it — no parser.
- **Outputs:**
  - **SVG wireframe** — every visible region as a positioned `<rect>`; FontStrings drawn with their
    real text in role/quality colors; textures as labeled translucent boxes; **collisions in red**.
    Flip WoW's bottom-left / Y-up origin to SVG top-left / Y-down.
  - **Text report** — ranked issues, each naming the frame(s) so the assistant maps them back to
    source as `file:line`.
- **Detection rules:**
  - **child-overflow**: visible child extends beyond a **clipping** parent (or beyond the root frame).
  - **sibling-overlap**: two *visible* frames, same parent+level, overlapping, not a designed pair.
  - **out-of-bounds**: visible region outside the root frame rect (e.g. past 832×447).
  - **text-truncation**: `IsTruncated()` true, or `GetStringWidth()` > containing width.
  - **zero-size-visible**: `isShown` but w or h ≈ 0.
  - **off-screen**: rect fully outside the screen rect.
  - Small px tolerance to avoid noise; thresholds configurable.

## Usage rules (ship in the repo README)

### Human (player)
- Reproduce the **exact** broken state (open the precise tab/mode) *before* `/uidump`.
- One dump = one UI state. Re-dump after every `/reload` or code change.
- Paste the whole copy-box, or drop the file into the consuming repo's gitignored `tmp/`.
  **Never hand-edit a dump.**

### LLM (consumer)
- `GetRect()` is **ground truth**; never infer geometry from reading Lua/XML. No dump → ask for one.
- Always run `tools/render.lua` and read the **SVG + report** before reasoning about layout.
- WoW origin is **bottom-left, Y-up**; the renderer flips to SVG top-left.
- `isShown=0` = created but invisible → exclude from overlap checks but note it.
- Distinguish **designed** overlap (child icon over its button) from **bug** overlap (visible siblings
  colliding) using parent / parentKey / frame level.
- Report each finding as `file:line` by grepping the frame name back into the target addon's source.
- **Verify a fix with a fresh dump**, not by re-reading code.

## Delivery of the dump into a sandbox (the only recurring human step)

The consuming assistant runs in a sandbox that only mounts addon source (no `WTF/`). Options,
cheapest-involvement first — **choose when wiring the runtime path:**
1. **Paste** the copy-box `return {…}` (default; zero setup).
2. **Host auto-sync**: a one-time host watcher copies `SavedVariables/Renderer.lua` →
   `<consumer-repo>/tmp/ui-dump.lua` on change; recurring action becomes just `/uidump` + `/reload`.
3. **Volume mount** `SavedVariables/` (and/or the `Renderer` repo) into the sandbox — pure
   convenience; correctness-neutral.

## Build phases

- **Phase 1 (this project):** producer addon + `tools/render.lua` (SVG + checker) + README rules.
  Exact fidelity; directly solves "let me see it without screenshots."
- **Phase 2 (optional, later):** fully-offline Lua-shim linter (execute the target addon's Lua under a
  faked WoW API, compute rects with no client) for instant feedback while coding — approximate, larger
  build, calibrated against Phase-1 dumps.

## Resolved decisions (2026-07-01)

All four open decisions are settled; see the finalized spec for detail:

- **Name & slash:** addon **Renderer**, slash **`/uidump`**, SavedVariables key **`RendererDB`**.
- **Anonymous-region ids:** **hybrid** — `GetName()` when named; else a parentKey chain with a typed
  `<ObjectType>#<n>` fallback for keyless hops (e.g. `GFAHAuctionFrame.ScrollBar.FontString#2`).
- **Default `/uidump` root:** **require an explicit `FrameName`**; bare `/uidump` prints a usage hint
  plus visible named children of `UIParent` (discovery aid); `/uidump UIParent` dumps everything on
  demand. Persistent default-root setting deferred (YAGNI).
- **Dump shape:** **flat** — `{ meta = {...}, regions = { <record>, ... } }`, each record carrying a
  `parent` id (not a nested tree).
