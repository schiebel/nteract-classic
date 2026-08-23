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
    if old not in text:
        print(f"SKIP {rel}: expected string not found -- diverged, check manually")
        continue
    p.write_text(text.replace(old, new, 1))
    print(f"OK   {rel}: {old} -> {new}")
PYEOF

echo ""
echo "== adding @electron/remote as a real dependency =="
python3 - <<'PYEOF'
import pathlib
p = pathlib.Path("applications/desktop/package.json")
text = p.read_text()
anchor = '"jmp": "^2.0.0",'
if anchor not in text:
    print("SKIP: anchor line for jmp not found -- add @electron/remote by hand")
else:
    text = text.replace(anchor, '"@electron/remote": "^2.0.8",\n    ' + anchor, 1)
    p.write_text(text)
    print("OK: added @electron/remote ^2.0.8")
PYEOF

echo ""
echo "== regenerating the lockfile (surfaces dependency-resolution breakage early) =="
cd applications/desktop
yarn install --ignore-engines
echo "OK: yarn install succeeded against the bumped pins"
