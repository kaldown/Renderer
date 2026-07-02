# Renderer

A generic World of Warcraft developer tool that lets an AI assistant **"see" how an addon UI
actually renders** — catching layout bugs (overlaps, overflow, truncation, off-screen) **without
screenshots**. The engine's own `GetRect()` geometry is exported from the running game and rendered
offline into an SVG wireframe plus a ranked issue report.

**→ The full usage contract — protocol loop, delivery rules, dump schema, how to read the report —
is [tools/PROTOCOL.md](tools/PROTOCOL.md).** That one file is everything a consuming repo needs; this
README covers install and development only.

## Two halves, two runtimes

| Half | Where it runs | What it is | Job |
|------|---------------|------------|-----|
| **Producer** (`addon/`) | Inside the WoW client | An addon (Lua) | `/uidump <Frame>` walks the frame subtree and serializes each region's engine-resolved geometry to a `return {…}` Lua table |
| **Consumer** (`tools/`) | Any machine with `lua5.1` | A standalone script (Lua) | Loads a dump and emits an **SVG wireframe** + a ranked **text report** |

The consumer needs no game files and no libraries — the dump is a native Lua table.

## Install the addon (producer)

Copy the `addon/` folder into your WoW AddOns directory, named `Renderer`:

```
<WoW>/_classic_era_/Interface/AddOns/Renderer/
    Renderer.toc
    Serialize.lua
    Renderer.lua
```

Then `/reload` (or restart the client). Built for **Classic Era 1.15.x** first; every version-risky
API is `pcall`-guarded, so it degrades gracefully elsewhere. If the client marks it out of date,
enable "Load out of date AddOns" or bump `## Interface:` in `Renderer.toc`.

## Quick usage

In game: reproduce the broken UI state, then `/uidump <FrameName>` (bare `/uidump` opens a frame
picker). On the dev machine:

```bash
lua5.1 tools/render.lua exchange/ui-dump.lua          # report + .svg + .report.txt beside the dump
lua5.1 tools/render.lua exchange/ui-dump.lua --all    # also show suppressed designed-chrome findings
```

`exchange/` is this repo's gitignored drop zone — dumps and rendered artifacts never enter git.
Consuming repos use their own `tmp/` instead; see [tools/PROTOCOL.md §3](tools/PROTOCOL.md#3-delivery-contract)
for the delivery contract and [§5](tools/PROTOCOL.md#5-reading-the-report) for reading the output.

## Develop

```bash
lua5.1 tools/tests/run.lua      # run the whole consumer + addon-simulation test suite
```

Tests are dependency-free (a ~40-line harness — no luarocks/busted). The consumer is built
test-first; the addon's serializer and traversal run headlessly against mock frames, so
producer↔consumer schema compatibility is verified without a client.

## Documentation map

- **[tools/PROTOCOL.md](tools/PROTOCOL.md)** — the canonical usage contract (travels with every consumer copy; start here).
- [`docs/BACKLOG.md`](docs/BACKLOG.md) — roadmap.
- [`docs/design.md`](docs/design.md) — historical design rationale.
- [`exchange/README.md`](exchange/README.md) — this repo's dump drop zone (where to leave files for review).
