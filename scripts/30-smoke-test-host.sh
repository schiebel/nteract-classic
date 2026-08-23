#!/usr/bin/env bash
set -euo pipefail
cd .scratch

echo "== smoke test: load + round-trip under the host Node ABI =="
echo "   NOTE: this does NOT prove Electron ABI compatibility -- that's step 5."

node <<'EOF'
const zmq = require('zeromq');
console.log('libzmq version reported through the addon:', zmq.version);

const pub = zmq.socket('pub');
const sub = zmq.socket('sub');

pub.bindSync('tcp://127.0.0.1:44125');
sub.connect('tcp://127.0.0.1:44125');
sub.subscribe('');

const timer = setTimeout(() => {
  console.error('FAIL: no message received within 3s');
  process.exit(1);
}, 3000);

sub.on('message', (msg) => {
  clearTimeout(timer);
  console.log('OK: real PUB/SUB round trip over TCP, received:', msg.toString());
  pub.close();
  sub.close();
  process.exit(0);
});

setTimeout(() => pub.send('hello from a fresh arm64 build'), 200);
EOF
