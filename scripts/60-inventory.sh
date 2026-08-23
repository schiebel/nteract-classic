#!/usr/bin/env bash
set -euo pipefail
: "${REPO_DIR:?set in pixi.toml [activation.env]}"

echo "== inventory: confirming assumptions against ${REPO_DIR} =="

echo ""
echo "-- Electron version pins --"
grep -rn '"electron":' --include=package.json "${REPO_DIR}" | grep -v node_modules || echo "  (none -- already bumped?)"

echo ""
echo "-- electron.remote usage --"
grep -rln 'require("electron")\.remote\|require('"'"'electron'"'"')\.remote' "${REPO_DIR}/applications/desktop/src" 2>/dev/null || echo "  (none found)"

echo ""
echo "-- app.allowRendererProcessReuse (removed in Electron 11+) --"
grep -rn "allowRendererProcessReuse" "${REPO_DIR}/applications/desktop/src" 2>/dev/null || echo "  (none found)"

echo ""
echo "-- nodeIntegration: true sites (need contextIsolation: false alongside) --"
grep -rn "nodeIntegration:[[:space:]]*true" "${REPO_DIR}/applications/desktop/src" 2>/dev/null || echo "  (none found)"

echo ""
echo "If any of the above come back empty where you expected a hit, STOP --"
echo "the checkout has diverged from what these scripts assume."
