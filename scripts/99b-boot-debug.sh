#!/usr/bin/env bash
set -euo pipefail
: "${REPO_DIR:?}"
cd "${REPO_DIR}/applications/desktop"

echo "== booting with remote debugging enabled for interactive investigation =="
echo "   No source changes -- --remote-debugging-port is a standard Chromium/"
echo "   Electron CLI flag, independent of app code."
echo ""
echo "   Once the window appears:"
echo "     1. Open Chrome (or any Chromium-based browser -- not Safari) to"
echo "        http://localhost:9222"
echo "     2. Click the 'nteract' page entry -- opens real DevTools attached"
echo "        to the actual renderer"
echo "     3. Check the Console tab for the actual JS error"
echo ""
echo "   No auto-kill this time -- Ctrl+C here when you're done looking."
echo ""

NODE_ENV=development ./node_modules/.bin/electron . --remote-debugging-port=9222
