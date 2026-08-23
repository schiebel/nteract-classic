#!/usr/bin/env bash
set -euo pipefail
: "${REPO_DIR:?}"
cd "${REPO_DIR}/applications/desktop"

echo "== booting the real app under Electron 13 =="
echo "   Not a scripted pass/fail -- watch the console and the window."
echo "   Known risk points, roughly in order of likelihood:"
echo "     - crash on startup: another removed 7-vintage API besides"
echo "       allowRendererProcessReuse"
echo "     - blank/white window: contextIsolation or preload-path issue"
echo "     - window opens, no kernel connects: zeromq works in isolation"
echo "       (proven) but something in the app's own use of it broke"
echo "   Runs 25s then auto-terminates."
echo ""

NODE_ENV=development timeout 25 ./node_modules/.bin/electron . || true
echo ""
echo "== done (auto-terminated, or exited/crashed above) =="
