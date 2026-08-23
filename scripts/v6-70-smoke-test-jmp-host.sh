#!/usr/bin/env bash
set -euo pipefail
cd .scratch-v6

echo "== smoke test: real JMP Message round trip through the compat shim =="

node <<'EOF'
const jmp = require("jmp");

async function main() {
  const KEY = "test-secret-key";
  const SCHEME = "sha256";

  const dealer1 = new jmp.Socket("dealer", SCHEME, KEY);
  const dealer2 = new jmp.Socket("dealer", SCHEME, KEY);

  // Bind directly on the underlying v6 socket for test setup only -- the
  // real app never binds (kernels bind, clients always connect).
  await dealer1._zmq.bind("tcp://127.0.0.1:44130");
  dealer2.connect("tcp://127.0.0.1:44130");

  const timer = setTimeout(() => {
    console.error("FAIL: no message received within 3s");
    process.exit(1);
  }, 3000);

  dealer1.on("message", (msg) => {
    clearTimeout(timer);
    console.log("OK: JMP Message round trip, decoded + signature-verified:");
    console.log("    msg_type:", msg.header.msg_type);
    dealer1.close();
    dealer2.close();
    process.exit(0);
  });

  setTimeout(() => {
    const msg = new jmp.Message({
      header: {
        msg_id: "test-1", username: "probe", session: "test-session",
        msg_type: "kernel_info_request", version: "5.0",
      },
      content: {},
    });
    dealer2.send(msg);
  }, 200);
}

main().catch((err) => { console.error("FAIL:", err); process.exit(1); });
EOF
