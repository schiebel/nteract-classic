#!/usr/bin/env bash
set -euo pipefail
cd .scratch

echo "== [1/2] yarn install, forcing a from-source build =="
echo "   No darwin-arm64 prebuilt binaries were ever published for zeromq@5.2.0"
echo "   (checked the package's actual GitHub release assets) -- so this always"
echo "   falls through to: ./configure && make (libzmq 4.2.2) && node-gyp rebuild"
export npm_config_build_from_source=true
yarn install --ignore-engines

echo ""
echo "== [2/2] confirming the build artifact exists =="
test -f node_modules/zeromq/build/Release/zmq.node && \
  echo "OK: node_modules/zeromq/build/Release/zmq.node built" || \
  { echo "FAIL: zmq.node was not produced"; exit 1; }
