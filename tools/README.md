# Renderer consumer (`tools/`)

Turns a `/uidump` geometry dump into an SVG wireframe + a ranked issue report:

    lua5.1 render.lua <path-to-ui-dump.lua>

**The full manual — dump, transpose, render, read — is [PROTOCOL.md](PROTOCOL.md), in this
folder.** This folder is self-contained: always copy it whole (`render.lua` needs `lib/`
beside it). Verify a copy with `lua5.1 tests/run.lua` (addon-simulation specs auto-skip when
the `addon/` folder isn't present).
