#!/usr/bin/env bash
set -euo pipefail
cd .scratch

: "${TARGET_ELECTRON_VERSION:?}"
: "${TARGET_ARCH:?}"

echo "== rebuilding zeromq's native addon against Electron ${TARGET_ELECTRON_VERSION} (${TARGET_ARCH}) =="
echo "   Electron ${TARGET_ELECTRON_VERSION} bundles a ~2021 V8, predating the"
echo "   GetInternalField()->Local<Data> change that just broke the host build."

npx --yes @electron/rebuild \
  -v "${TARGET_ELECTRON_VERSION}" \
  -a "${TARGET_ARCH}" \
  -f \
  -w zeromq \
  -m .

echo ""
test -f node_modules/zeromq/build/Release/zmq.node && \
  echo "OK: zmq.node built against Electron ${TARGET_ELECTRON_VERSION}" || \
  { echo "FAIL -- see scripts/41-rebuild-for-electron-manual.sh for the manual fallback"; exit 1; }
