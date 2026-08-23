#!/usr/bin/env bash
set -euo pipefail
: "${REPO_DIR:?}"
cd "${REPO_DIR}/applications/desktop"

echo "== rebuilding all native modules against Electron ${TARGET_ELECTRON_VERSION:-13.6.9} =="
yarn install:app-deps

test -f node_modules/zeromq/build/Release/zmq.node && \
  echo "OK: zeromq addon present in the real app tree" || \
  { echo "FAIL: zeromq addon missing after install:app-deps"; exit 1; }
