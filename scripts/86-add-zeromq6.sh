#!/usr/bin/env bash
set -euo pipefail
: "${REPO_DIR:?}"
cd "${REPO_DIR}/applications/desktop"

echo "== adding zeromq@6.6.0 as a direct dependency =="
python3 <<'PYEOF'
import json, pathlib
p = pathlib.Path("package.json")
data = json.loads(p.read_text())
deps = data.setdefault("dependencies", {})
if deps.get("zeromq") == "6.6.0":
    print("OK: zeromq@6.6.0 already present (skipping, idempotent)")
else:
    deps["zeromq"] = "6.6.0"
    p.write_text(json.dumps(data, indent=2) + "\n")
    print("OK: added zeromq@6.6.0")
PYEOF

echo ""
echo "== writing .npmrc: skip vcpkg (stale baseline pin -- confirmed no"
echo "   newer 6.x release fixes it), use pixi-provided libzmq instead =="
cat > .npmrc <<'EOF'
build_from_source=true
zmq_shared=true
macosx_deployment_target=11.0
EOF

echo ""
echo "== yarn install --ignore-scripts: pull zeromq6 sources only =="
echo "   An unscoped build here would also re-trigger sharp's node-gyp"
echo "   crash. Zeromq6 gets built on its own, scoped, in the next step."
yarn install --ignore-engines --ignore-scripts
echo "OK: zeromq6 source present, not yet built"
