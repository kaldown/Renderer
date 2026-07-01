#!/usr/bin/env bash
# One-shot setup for a fresh sandbox: install the Lua 5.1 interpreter (not
# preinstalled) and run the test suite. Idempotent.
set -euo pipefail
cd "$(dirname "$0")/.."

# Guard against virtiofs filemode flips reaching git history: ignore exec-bit
# changes entirely (the mount flips +x on files it touches), and keep the
# pre-commit belt-and-braces check (see .githooks/pre-commit).
git config core.fileMode false
git config core.hooksPath .githooks

if ! command -v lua5.1 >/dev/null 2>&1; then
  echo ">> installing lua5.1 ..."
  sudo apt-get update -qq
  sudo apt-get install -y lua5.1
fi
echo ">> $(lua5.1 -v 2>&1)"

# Optional: SVG -> PNG viewer, so rendered wireframes can be eyeballed. Non-fatal.
if ! command -v rsvg-convert >/dev/null 2>&1; then
  sudo apt-get install -y librsvg2-bin >/dev/null 2>&1 || echo ">> (rsvg-convert unavailable; SVG->PNG preview disabled)"
fi

echo ">> running test suite ..."
lua5.1 tools/tests/run.lua
