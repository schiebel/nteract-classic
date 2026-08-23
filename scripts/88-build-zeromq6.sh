#!/usr/bin/env bash
set -euo pipefail
: "${REPO_DIR:?}"
cd "${REPO_DIR}/applications/desktop"

echo "== building zeromq6 directly, scoped to just this package =="
echo "   Bypassing yarn/npm entirely for this step: avoids re-triggering"
echo "   a whole-tree reconciliation (touching sharp again), and avoids"
echo "   relying on .npmrc's env vars surviving yarn's own child-process"
echo "   spawning. Exporting the flags directly here instead."

(
  cd node_modules/zeromq
  export npm_config_build_from_source=true
  export npm_config_zmq_shared=true
  export npm_config_macosx_deployment_target=11.0
  node script/install.js
)

ADDON=$(find node_modules/zeromq -iname "*.node" | head -1)
if [ -z "$ADDON" ]; then
  echo "FAIL: no .node artifact found under node_modules/zeromq"
  exit 1
fi
echo "OK: found $ADDON"

echo ""
echo "== confirming jmp resolves the patched shim + built addon =="
node -e "
const jmp = require('./node_modules/jmp');
const s = new jmp.Socket('dealer', 'sha256', 'test');
console.log('OK: jmp.Socket constructs cleanly with zeromq6 backing it');
s.close();
"
