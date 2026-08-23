#!/usr/bin/env bash
set -euo pipefail
: "${REPO_DIR:?}"
cd "${REPO_DIR}/applications/desktop"

echo "== checking the 'Node.js (nteract)' kernel dependency (ijavascript) =="
if [ -d node_modules/ijavascript ]; then
  echo "OK: node_modules/ijavascript present"
  test -f node_modules/ijavascript/lib/kernel.js && \
    echo "OK: lib/kernel.js entry point present" || \
    echo "FAIL: lib/kernel.js missing"

  echo ""
  echo "-- ijavascript's OWN jmp/zeromq (separate dependency tree from the app's) --"
  find node_modules/ijavascript/node_modules -maxdepth 1 \( -iname "jmp" -o -iname "zeromq" \) 2>/dev/null
  echo ""
  echo "-- any compiled native addons under it --"
  find node_modules/ijavascript -iname "*.node" 2>/dev/null
else
  echo "FAIL: node_modules/ijavascript not found."
  echo "      kernel-specs.ts references node_modules/ijavascript/lib/kernel.js"
  echo "      directly -- if it's missing, that alone explains 'not connected'."
fi
