#!/usr/bin/env bash
set -euo pipefail
: "${REPO_DIR:?set in pixi.toml [activation.env]}"

if [ -d "${REPO_DIR}/.git" ]; then
  echo "== ${REPO_DIR} already exists, skipping clone =="
  echo "   (delete it and rerun this task for a fresh checkout)"
else
  echo "== cloning nteract/archived-desktop-app @ v0.28.0 into ${REPO_DIR} =="
  git clone --depth 1 --branch v0.28.0 \
    https://github.com/nteract/archived-desktop-app.git "${REPO_DIR}"
fi

echo ""
echo "== confirming the checked-out tag =="
tag="$(git -C "${REPO_DIR}" describe --tags)"
echo "   ${tag}"
if [ "${tag}" != "v0.28.0" ]; then
  echo "WARNING: expected v0.28.0, got '${tag}' -- everything else in this"
  echo "project assumes the exact v0.28.0 source. Proceed with caution."
fi
