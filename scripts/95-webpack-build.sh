#!/usr/bin/env bash
set -euo pipefail
: "${REPO_DIR:?}"
cd "${REPO_DIR}/applications/desktop"

echo "== webpack dev build =="
yarn build
test -f lib/webpacked-main.js && \
  echo "OK: lib/webpacked-main.js produced" || \
  { echo "FAIL: main bundle missing"; exit 1; }
