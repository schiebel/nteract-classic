#!/usr/bin/env bash
set -euo pipefail
cd .scratch

: "${TARGET_ELECTRON_VERSION:?set in pixi.toml [activation.env]}"
: "${TARGET_ARCH:?set in pixi.toml [activation.env]}"

echo "== rebuilding zeromq's native addon against Electron ${TARGET_ELECTRON_VERSION} (${TARGET_ARCH}) =="
echo "   Electron's bundled V8 is not guaranteed ABI-identical to upstream Node"
echo "   at the same version number -- this is the real test."

npx --yes @electron/rebuild \
  -v "${TARGET_ELECTRON_VERSION}" \
  -a "${TARGET_ARCH}" \
  -f \
  -w zeromq \
  -m .

echo ""
echo "== pulling the matching Electron binary itself, needed for step 5 =="
if [ ! -d node_modules/electron ]; then
  npm install --no-save "electron@${TARGET_ELECTRON_VERSION}"
fi
