#!/usr/bin/env bash
set -euo pipefail
cd .scratch-v6

cat > package.json <<'EOF'
{
  "name": "zeromq6-arm64-probe",
  "version": "0.0.0",
  "private": true,
  "dependencies": {
    "zeromq": "6.6.0"
  }
}
EOF

echo "== scratch project initialized, pinned to zeromq@6.6.0 directly =="
echo "   (testing the library itself first, before wiring in the jmp shim)"
