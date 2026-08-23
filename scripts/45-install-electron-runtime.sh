#!/usr/bin/env bash
set -euo pipefail
cd .scratch

: "${TARGET_ELECTRON_VERSION:?}"

echo "== installing the actual Electron ${TARGET_ELECTRON_VERSION} runtime binary =="
echo "   (@electron/rebuild only fetches headers to compile against -- it does"
echo "   not install the runtime itself, which step 5 needs in order to execute)"

if [ ! -x node_modules/.bin/electron ]; then
  npm install --no-save "electron@${TARGET_ELECTRON_VERSION}"
fi

test -x node_modules/.bin/electron && \
  echo "OK: node_modules/.bin/electron present" || \
  { echo "FAIL: electron binary not installed"; exit 1; }
