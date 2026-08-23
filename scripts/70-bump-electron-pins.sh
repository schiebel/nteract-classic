#!/usr/bin/env bash
set -euo pipefail
: "${REPO_DIR:?}"
: "${TARGET_ELECTRON_VERSION:?}"

cd "${REPO_DIR}"
echo "== bumping electron pins: 7.3.x -> ${TARGET_ELECTRON_VERSION} =="

python3 - "$TARGET_ELECTRON_VERSION" <<'PYEOF'
import sys, pathlib

target = sys.argv[1]
edits = [
    ("package.json", '"electron": "7.3.3"', f'"electron": "{target}"'),
    ("applications/desktop/package.json", '"electron": "7.3.3"', f'"electron": "{target}"'),
    ("packages/mythic-windowing/package.json", '"electron": "7.3.2"', f'"electron": "{target}"'),
]

for rel, old, new in edits:
    p = pathlib.Path(rel)
    text = p.read_text()
    if new in text:
        print(f"OK   {rel}: already at {target} (skipping, idempotent)")
    elif old in text:
        p.write_text(text.replace(old, new, 1))
        print(f"OK   {rel}: {old} -> {new}")
    else:
        print(f"SKIP {rel}: neither old nor target string found -- genuinely diverged, check manually")
PYEOF

echo ""
echo "== adding @electron/remote as a real dependency =="
python3 - <<'PYEOF'
import pathlib
p = pathlib.Path("applications/desktop/package.json")
text = p.read_text()
if '"@electron/remote"' in text:
    print("OK: @electron/remote already present (skipping, idempotent)")
else:
    anchor = '"jmp": "^2.0.0",'
    if anchor not in text:
        print("SKIP: anchor line for jmp not found -- add @electron/remote by hand")
    else:
        text = text.replace(anchor, '"@electron/remote": "^2.0.8",\n    ' + anchor, 1)
        p.write_text(text)
        print("OK: added @electron/remote ^2.0.8")
PYEOF

echo ""
echo "== regenerating the lockfile ONLY -- deferring all native compilation to =="
echo "== the dedicated rebuild-native-deps stage (piece 90), same reasoning as =="
echo "== the zeromq scratch probe: the project's own bundled node-gyp is a stale"
echo "== 2020-era version that crashes under Node 22 regardless of Electron/arch."
cd applications/desktop
yarn install --ignore-engines --ignore-scripts
echo "OK: yarn install succeeded (sources fetched, nothing compiled yet)"
