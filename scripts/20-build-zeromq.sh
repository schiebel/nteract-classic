#!/usr/bin/env bash
set -euo pipefail
cd .scratch

echo "== yarn install --ignore-scripts =="
echo "   Skipping the automatic build: compiling zeromq@5 against the host"
echo "   Node's V8 (>=21) always fails -- zeromq/zeromq.js#592, closed wontfix."
echo "   libzmq itself is plain C with zero V8/Node dependency, so this isn't"
echo "   a risk -- we already proved it compiles clean. The only real remaining"
echo "   question is the addon-vs-Electron-headers step, done explicitly next."
yarn install --ignore-scripts --ignore-engines

test -d node_modules/zeromq && echo "OK: zeromq source present, not yet built"
