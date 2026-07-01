# exchange/ — dump drop zone

This folder is the hand-off point between the **in-game addon** and the **consumer tool**.

## Protocol

1. In WoW: reproduce the exact broken UI state, then run `/uidump <FrameName>`.
2. Copy the whole copy-box (Ctrl-A, Ctrl-C) **or** grab `SavedVariables/Renderer.lua`.
3. Save it here as **`ui-dump.lua`** (a `return { … }` Lua table).
4. Render it:  `lua5.1 tools/render.lua exchange/ui-dump.lua`
   → writes `exchange/ui-dump.svg` and `exchange/ui-dump.report.txt` beside it, and prints the report.

## Git

**Only this README is tracked.** Every dump and rendered artifact in this folder is gitignored on
purpose — UI dumps are throwaway debugging data and must never enter git history. See `.gitignore`
(`exchange/*` with `!exchange/README.md`).
