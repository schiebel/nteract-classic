#!/usr/bin/env bash
set -euo pipefail
cd .scratch

cat > package.json <<'EOF'
{
  "name": "zeromq-arm64-probe",
  "version": "0.0.0",
  "private": true,
  "dependencies": {
    "jmp": "2.0.0"
  }
}
EOF

echo "== scratch project initialized, pinned to jmp@2.0.0 =="
echo "   (resolves zeromq@5.2.0 -- identical to applications/desktop/yarn.lock)"
