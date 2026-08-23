#!/usr/bin/env bash
set -euo pipefail
cd .scratch-v6

echo "== smoke test: load + round-trip under the host Node ABI =="

node <<'EOF'
const zmq = require("zeromq");

async function main() {
  const dealer1 = new zmq.Dealer();
  const dealer2 = new zmq.Dealer();

  await dealer1.bind("tcp://127.0.0.1:44127");
  dealer2.connect("tcp://127.0.0.1:44127");

  const timer = setTimeout(() => {
    console.error("FAIL: no message received within 3s");
    process.exit(1);
  }, 3000);

  (async () => {
    for await (const [msg] of dealer1) {
      clearTimeout(timer);
      console.log("OK: real round trip over TCP, received:", msg.toString());
      dealer1.close();
      dealer2.close();
      process.exit(0);
    }
  })();

  await dealer2.send("hello from a fresh zeromq6 build");
}

main().catch((err) => {
  console.error("FAIL:", err);
  process.exit(1);
});
EOF
