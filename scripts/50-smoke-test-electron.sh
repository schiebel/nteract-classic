#!/usr/bin/env bash
set -euo pipefail
cd .scratch

: "${TARGET_ELECTRON_VERSION:?}"
echo "== smoke test: load + round-trip *inside a real Electron ${TARGET_ELECTRON_VERSION} process* =="

cat > electron-smoketest.js <<'EOF'
const zmq = require('zeromq');
console.log('[electron main process] libzmq version:', zmq.version);

const pub = zmq.socket('pub');
const sub = zmq.socket('sub');

pub.bindSync('tcp://127.0.0.1:44126');
sub.connect('tcp://127.0.0.1:44126');
sub.subscribe('');

const timer = setTimeout(() => {
  console.error('FAIL: no message received within 3s inside Electron');
  process.exit(1);
}, 3000);

sub.on('message', (msg) => {
  clearTimeout(timer);
  console.log('OK: real PUB/SUB round trip, *inside Electron*, received:', msg.toString());
  pub.close();
  sub.close();
  process.exit(0);
});

setTimeout(() => pub.send('hello from inside Electron main process'), 200);
EOF

./node_modules/.bin/electron electron-smoketest.js --no-sandbox
