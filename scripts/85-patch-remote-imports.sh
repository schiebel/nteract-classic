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
        print(f"SKIP {rel} ({label}): expected text not found -- check manually")
        return
    p.write_text(text.replace(old, new, 1))
    print(f"OK   {rel}: {label}")

GUARD = 'const remote = process.type === "renderer" ? require("@electron/remote") : undefined;'

patch("src/notebook/native-window.ts",
    'import * as remote from "@electron/remote";', GUARD, "process-guarded remote")

patch("src/common/commands/by-menu/file.tsx",
    'import * as remote from "@electron/remote";', GUARD, "process-guarded remote")

patch("src/common/commands/utils/directories.ts",
    'import * as remote from "@electron/remote";', GUARD, "process-guarded remote")

patch("src/common/commands/utils/dialogs.ts",
    'import * as remote from "@electron/remote";', GUARD, "process-guarded remote")

patch("src/notebook/global-events.ts",
    'import * as remote from "@electron/remote";', GUARD, "process-guarded remote")

patch("src/notebook/index.tsx",
    'import * as remote from "@electron/remote";', GUARD, "process-guarded remote")
PYEOF
