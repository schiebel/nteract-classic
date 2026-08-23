#!/usr/bin/env bash
set -euo pipefail
cd .scratch/node_modules/zeromq

: "${TARGET_ELECTRON_VERSION:?}"
: "${TARGET_ARCH:?}"

echo "== [1/2] building libzmq 4.2.2 (plain C, no V8/Node dependency -- already proven safe) =="
node scripts/preinstall.js

echo ""
echo "== [2/2] compiling the addon against Electron's headers explicitly =="
npx node-gyp rebuild \
  --target="${TARGET_ELECTRON_VERSION}" \
  --arch="${TARGET_ARCH}" \
  --dist-url=https://artifacts.electronjs.org/headers/dist
