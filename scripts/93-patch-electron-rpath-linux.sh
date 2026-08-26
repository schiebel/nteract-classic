#!/usr/bin/env bash
set -euo pipefail

ELECTRON_DIST_DIR="${1:?usage: $0 <path-to-node_modules/electron/dist>}"

if [ "$(uname)" != "Linux" ]; then
  exit 0
fi

: "${CONDA_PREFIX:?this must run inside an activated pixi environment}"

echo "== patching RPATH into Electron's own binaries (Linux only) =="
echo "   Baked into the binary, not an env var -- stays scoped to Electron's"
echo "   own dynamic linking, never leaks into a launched kernel subprocess,"
echo "   the way LD_LIBRARY_PATH would."

LIBDIR="${CONDA_PREFIX}/lib"

find "${ELECTRON_DIST_DIR}" -type f | while read -r f; do
  patchelf --add-rpath "${LIBDIR}" "$f" 2>/dev/null || true
done

echo "OK: patched ELF files under ${ELECTRON_DIST_DIR} (non-ELF files skipped silently)"
