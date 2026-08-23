#!/usr/bin/env bash
set -euo pipefail
cd .scratch-v6

echo "== adding jmp@2.0.0 (same zeromq6 build already verified) =="
python3 - <<'PYEOF'
import json, pathlib
p = pathlib.Path("package.json")
data = json.loads(p.read_text())
data.setdefault("dependencies", {})["jmp"] = "2.0.0"
p.write_text(json.dumps(data, indent=2) + "\n")
PYEOF

yarn install --ignore-engines --ignore-scripts
echo "OK: jmp@2.0.0 source present (--ignore-scripts: skip its nested,"
echo "    unused zeromq@5 install attempt -- already proven broken)"
