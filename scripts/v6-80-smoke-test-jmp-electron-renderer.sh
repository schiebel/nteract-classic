#!/usr/bin/env bash
set -euo pipefail
: "${TARGET_ELECTRON_VERSION:?}"
cd .scratch-v6

if [ ! -f node_modules/electron/path.txt ]; then
  echo "== electron runtime missing or incomplete -- reinstalling =="
  echo "   Checking path.txt specifically, not just the directory: a"
  echo "   directory can exist but be broken (e.g. from --ignore-scripts"
  echo "   skipping electron's own postinstall, which is what actually"
  echo "   downloads the binary and writes path.txt)."
  rm -rf node_modules/electron

  echo "   --ignore-scripts on the outer npm install: npm reconciles the"
  echo "   WHOLE tree against every package.json, not just the one package"
  echo "   requested. jmp's own manifest still declares zeromq@5 (we only"
  echo "   patched its index.js, never its manifest) -- an unguarded install"
  echo "   would resurrect and try to compile the nested zeromq@5 we"
  echo "   deliberately removed in v6-60, straight back into the"
  echo "   already-diagnosed nan/V8 wontfix crash."
  npm install --no-save --ignore-scripts "electron@${TARGET_ELECTRON_VERSION}"

  echo "== defensively re-removing any resurrected nested zeromq@5 =="
  rm -rf node_modules/jmp/node_modules/zeromq

  echo "== running electron's own postinstall explicitly =="
  echo "   (skipped above by --ignore-scripts on the outer command -- this"
  echo "   is what downloads the platform binary and writes path.txt; same"
  echo "   fix, same root cause, as script 92 in the real app pipeline)"
  node node_modules/electron/install.js
fi

test -f node_modules/electron/path.txt && \
  echo "OK: node_modules/electron/path.txt present" || \
  { echo "FAIL: electron install still incomplete"; exit 1; }

echo "== the real test: full JMP Message round trip inside an Electron RENDERER =="

cat > jmp-renderer-test.html <<'EOF'
<!DOCTYPE html>
<html><body>
<script>
(async () => {
  const { ipcRenderer } = require("electron");
  try {
    const jmp = require("jmp");
    const KEY = "test-secret-key";
    const SCHEME = "sha256";

    const dealer1 = new jmp.Socket("dealer", SCHEME, KEY);
    const dealer2 = new jmp.Socket("dealer", SCHEME, KEY);

    await dealer1._zmq.bind("tcp://127.0.0.1:44131");
    dealer2.connect("tcp://127.0.0.1:44131");

    const timeout = setTimeout(() => {
      ipcRenderer.send("probe-result", { ok: false, message: "no message received within 3s" });
    }, 3000);

    dealer1.on("message", (msg) => {
      clearTimeout(timeout);
      ipcRenderer.send("probe-result", {
        ok: true,
        message: "JMP Message round trip inside Electron RENDERER, decoded + signature-verified, msg_type: " + msg.header.msg_type,
      });
      dealer1.close();
      dealer2.close();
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
  } catch (err) {
    ipcRenderer.send("probe-result", { ok: false, message: err.message + "\n" + (err.stack || "") });
  }
})();
</script>
</body></html>
EOF

cat > jmp-main-test.js <<'EOF'
const { app, BrowserWindow, ipcMain } = require("electron");

app.whenReady().then(() => {
  const win = new BrowserWindow({
    show: false,
    webPreferences: { nodeIntegration: true, contextIsolation: false },
  });

  ipcMain.once("probe-result", (event, result) => {
    console.log(result.ok ? "OK: " + result.message : "FAIL: " + result.message);
    app.exit(result.ok ? 0 : 1);
  });

  win.loadFile("jmp-renderer-test.html");

  setTimeout(() => {
    console.error("FAIL: timed out waiting for renderer probe result");
    app.exit(1);
  }, 8000);
});
EOF

./node_modules/.bin/electron jmp-main-test.js --no-sandbox
