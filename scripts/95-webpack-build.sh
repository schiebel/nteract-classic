#!/usr/bin/env bash
set -euo pipefail
: "${REPO_DIR:?}"
cd "${REPO_DIR}/applications/desktop"

echo "== webpack dev build =="
echo "   NODE_OPTIONS=--openssl-legacy-provider: this webpack 4 (2020-vintage)"
echo "   calls crypto.createHash('md4') for module hashing. OpenSSL 3 (default"
echo "   since Node 17) dropped MD4 from its default provider -- unrelated to"
echo "   Electron/arm64, just a second independent multi-year age gap in the"
echo "   toolchain. The flag re-enables the legacy provider; still valid on"
echo "   Node 22 today."
NODE_OPTIONS=--openssl-legacy-provider yarn build

test -f lib/webpacked-main.js && \
  echo "OK: lib/webpacked-main.js produced" || \
  { echo "FAIL: main bundle missing"; exit 1; }
