#!/usr/bin/env bash
set -euo pipefail
: "${PIXI_PROJECT_ROOT:?}"
rm -rf "${PIXI_PROJECT_ROOT}/.jupyter-sandbox"
rm -rf "${PIXI_PROJECT_ROOT}/.scratch-kernel-discovery"
echo "OK: removed. Nothing outside these two directories was ever touched."
