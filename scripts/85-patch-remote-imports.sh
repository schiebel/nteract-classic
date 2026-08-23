#!/usr/bin/env bash
set -euo pipefail
: "${REPO_DIR:?}"
cd "${REPO_DIR}/applications/desktop"

echo "== patching remote imports directly from pristine to the final guarded form =="
echo "   Previous version only upgraded an already-patched intermediate state"
echo "   -- no path from a truly pristine checkout, which is exactly what"
echo "   silently broke here. Collapsed into one direct transform."

python3 <<'PYEOF'
import pathlib

GUARD = 'const remote = process.type === "renderer" ? require("@electron/remote") : undefined;'

def patch(rel, old, new, label):
    p = pathlib.Path(rel)
    text = p.read_text()
    if new in text:
        print(f"OK   {rel} ({label}): already patched (skipping, idempotent)")
        return
    if old not in text:
        print(f"SKIP {rel} ({label}): expected pristine text not found -- check manually")
        return
    p.write_text(text.replace(old, new, 1))
    print(f"OK   {rel}: {label}")

patch("src/notebook/native-window.ts",
    'import { remote } from "electron";', GUARD, "remote import")

patch("src/common/commands/by-menu/file.tsx",
    'import { app, dialog, remote } from "electron";',
    'import { app, dialog } from "electron";\n' + GUARD,
    "remote import")

patch("src/common/commands/utils/directories.ts",
    'import { remote } from "electron";', GUARD, "remote import")

patch("src/common/commands/utils/dialogs.ts",
    'import { remote } from "electron";', GUARD, "remote import")

patch("src/notebook/global-events.ts",
    'import { Event, ipcRenderer as ipc, remote } from "electron";',
    'import { Event, ipcRenderer as ipc } from "electron";\n' + GUARD,
    "remote import")

patch("src/notebook/index.tsx",
    'import { ipcRenderer as ipc, remote } from "electron";',
    'import { ipcRenderer as ipc } from "electron";\n' + GUARD,
    "remote import")
PYEOF
