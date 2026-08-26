#!/usr/bin/env bash
set -euo pipefail
: "${TARGET_ELECTRON_VERSION:?}"
cd .scratch-v6

echo "== the real test: loading zeromq@6 inside an actual Electron RENDERER =="
echo "   This is exactly the scenario that broke zeromq@5 (non-context-aware"
echo "   native module in renderer, Electron issue #18397). N-API modules are"
echo "   context-aware by default -- verifying that directly, not assuming it."

if [ ! -d node_modules/electron ]; then
  npm install --no-save "electron@${TARGET_ELECTRON_VERSION}"
fi

bash "${PIXI_PROJECT_ROOT}/scripts/93-patch-electron-rpath-linux.sh" "$(pwd)/node_modules/electron/dist"

cat > renderer-test.html <<'EOF'
<!DOCTYPE html>
<html><body>
<script>
(async () => {
  const { ipcRenderer } = require("electron");
  try {
    const zmq = require("zeromq");
    const dealer1 = new zmq.Dealer();
    const dealer2 = new zmq.Dealer();
    await dealer1.bind("tcp://127.0.0.1:44128");
    dealer2.connect("tcp://127.0.0.1:44128");

    const timeout = setTimeout(() => {
      ipcRenderer.send("probe-result", { ok: false, message: "no message received within 3s" });
    }, 3000);

    (async () => {
      for await (const [msg] of dealer1) {
        clearTimeout(timeout);
        ipcRenderer.send("probe-result", { ok: true, message: "real round trip inside Electron RENDERER, received: " + msg.toString() });
        dealer1.close();
        dealer2.close();
        return;
      }
    })();

    await dealer2.send("hello from inside the Electron renderer process");
  } catch (err) {
    ipcRenderer.send("probe-result", { ok: false, message: err.message + "\n" + (err.stack || "") });
  }
})();
</script>
</body></html>
EOF

cat > main-test.js <<'EOF'
const { app, BrowserWindow, ipcMain } = require("electron");

app.whenReady().then(() => {
  const win = new BrowserWindow({
    show: false,
    webPreferences: {
      nodeIntegration: true,
      contextIsolation: false,
    },
  });

  ipcMain.once("probe-result", (event, result) => {
    console.log(result.ok ? "OK: " + result.message : "FAIL: " + result.message);
    app.exit(result.ok ? 0 : 1);
  });

  win.loadFile("renderer-test.html");

  setTimeout(() => {
    console.error("FAIL: timed out waiting for renderer probe result");
    app.exit(1);
  }, 8000);
});
EOF

./node_modules/.bin/electron main-test.js --no-sandbox
