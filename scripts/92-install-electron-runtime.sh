#!/usr/bin/env bash
set -euo pipefail
: "${PIXI_PROJECT_ROOT:?}"
: "${REPO_DIR:?}"
cd "${REPO_DIR}/applications/desktop"

echo "== installing the actual Electron runtime binary =="
echo "   bump-electron-pins used --ignore-scripts, which also skipped the"
echo "   electron package's own postinstall (the thing that downloads the"
echo "   platform/arch zip and writes path.txt). rebuild-native-deps only"
echo "   rebuilds native addons (zeromq) -- separate concern, separate step,"
echo "   same distinction as script 45 in the zeromq scratch probe."

if [ -f node_modules/electron/path.txt ]; then
  echo "OK: node_modules/electron/path.txt already present, skipping"
else
  node node_modules/electron/install.js
fi

test -f node_modules/electron/path.txt && \
  echo "OK: Electron runtime installed" || \
  { echo "FAIL: node_modules/electron/path.txt still missing"; exit 1; }

bash "${PIXI_PROJECT_ROOT}/scripts/93-patch-electron-rpath-linux.sh" "$(pwd)/node_modules/electron/dist"
