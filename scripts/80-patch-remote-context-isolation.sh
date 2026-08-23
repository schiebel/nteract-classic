#!/usr/bin/env bash
set -euo pipefail
: "${REPO_DIR:?}"
cd "${REPO_DIR}/applications/desktop"

python3 <<'PYEOF'
import pathlib

def patch(rel, old, new, label):
    p = pathlib.Path(rel)
    text = p.read_text()
    if new in text:
        print(f"OK   {rel} ({label}): already patched (skipping, idempotent)")
        return
    if old not in text:
        print(f"SKIP {rel} ({label}): neither old nor new text found -- genuinely diverged, check manually")
        return
    p.write_text(text.replace(old, new, 1))
    print(f"OK   {rel}: {label}")

patch(
    "src/main/index.ts",
    '''// FIXME: Needed to load zeromq for now, but deprecated and to be removed in
//        electron@11. Need to figure out how to get a version of zmq that
//        complies with the new requirements for native modules.
//        See also: https://github.com/electron/electron/issues/18397
app.allowRendererProcessReuse = false;''',
    '''// @electron/remote must be initialized once, early, before any window is
// created. Replaces the built-in `remote` module removed in Electron 14
// (see auth.ts). Also replaces the old allowRendererProcessReuse workaround,
// which was itself removed in Electron 11.
require("@electron/remote/main").initialize();''',
    "allowRendererProcessReuse -> @electron/remote initialize()",
)

patch(
    "src/main/launch.ts",
    '''    webPreferences: { nodeIntegration: true }
  });''',
    '''    webPreferences: { nodeIntegration: true, contextIsolation: false }
  });
  require("@electron/remote/main").enable(win.webContents);''',
    "contextIsolation: false + remote enable()",
)

patch(
    "src/common/commands/utils/auth.ts",
    '''  const electronRemote = require("electron").remote;
  const win = new electronRemote.BrowserWindow({
    show: false,
    webPreferences: { zoomFactor: 0.75, nodeIntegration: true },
  });''',
    '''  const electronRemote = require("@electron/remote");
  const win = new electronRemote.BrowserWindow({
    show: false,
    webPreferences: { zoomFactor: 0.75, nodeIntegration: true, contextIsolation: false },
  });''',
    "electron.remote -> @electron/remote",
)
PYEOF

echo ""
echo "If any SKIP lines appeared above, patch that file by hand before continuing."
