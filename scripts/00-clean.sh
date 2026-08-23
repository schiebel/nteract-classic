#!/usr/bin/env bash
set -euo pipefail
echo "== clean: resetting .scratch =="
rm -rf .scratch
mkdir -p .scratch
