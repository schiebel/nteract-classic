#!/usr/bin/env bash
set -euo pipefail
cd .scratch-v6

echo "== yarn install, using a system (pixi-provided) libzmq instead of vcpkg =="
echo "   ZMQ_SHARED confirmed working last run -- vcpkg fully bypassed."
echo "   New fix: zeromq.js's own CMakeLists.txt passes a string default"
echo "   (\"10.15\") to CMake's option(), which is boolean-only -- CMake"
echo "   silently coerces it to OFF, which then reaches clang literally as"
echo "   -mmacosx-version-min=OFF. Overriding it explicitly here."

cat > .npmrc <<'EOF'
build_from_source=true
zmq_shared=true
macosx_deployment_target=11.0
EOF

yarn install --ignore-engines

echo ""
echo "== locating the built addon =="
ADDON=$(find node_modules/zeromq -iname "*.node" | head -1)
if [ -z "$ADDON" ]; then
  echo "FAIL: no .node artifact found under node_modules/zeromq"
  exit 1
fi
echo "OK: found $ADDON"
