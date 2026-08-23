#!/usr/bin/env bash
set -uo pipefail
: "${REPO_DIR:?}"
cd "${REPO_DIR}/applications/desktop"

echo "== testing shell-env in isolation =="
echo "   SHELL: $SHELL"
echo "   Self-contained timeout via setTimeout -- no dependency on the system"
echo "   'timeout' binary, which macOS doesn't ship by default."

node <<'EOF'
const shellEnv = require("shell-env");
console.log("calling shellEnv()...");

const killer = setTimeout(() => {
  console.log("TIMED OUT after 15s -- shellEnv() never resolved");
  process.exit(124);
}, 15000);

shellEnv().then(env => {
  clearTimeout(killer);
  console.log("RESOLVED, PATH:", env.PATH);
  process.exit(0);
}).catch(err => {
  clearTimeout(killer);
  console.log("REJECTED:", err.message);
  process.exit(1);
});
EOF
