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

patch(
    "src/main/index.ts",
    'import { buffer, first, last, skipUntil, takeUntil } from "rxjs/operators";',
    'import { buffer, first, last, skipUntil, takeUntil, tap } from "rxjs/operators";',
    "import tap operator",
)

patch(
    "src/main/index.ts",
    'const fullAppReady$ = zip(electronReady$, prepareEnv).pipe(first());',
    '''const fullAppReady$ = zip(
  electronReady$.pipe(tap(() => log.info("DIAG: electronReady$ fired"))),
  prepareEnv.pipe(tap(() => log.info("DIAG: prepareEnv fired"))),
).pipe(first());''',
    "tap electronReady$/prepareEnv",
)

patch(
    "src/main/index.ts",
    '''const appAndKernelSpecsReady$ = zip(
  fullAppReady$,
  windowReady$,
  kernelSpecs$,
);''',
    '''const appAndKernelSpecsReady$ = zip(
  fullAppReady$.pipe(tap(() => log.info("DIAG: fullAppReady$ fired"))),
  windowReady$.pipe(tap(() => log.info("DIAG: windowReady$ (react-ready) fired"))),
  kernelSpecs$.pipe(tap(() => log.info("DIAG: kernelSpecs$ fired"))),
).pipe(tap(() => log.info("DIAG: appAndKernelSpecsReady$ FULLY RESOLVED -- splash should close now")));''',
    "tap appAndKernelSpecsReady$ inputs + final gate",
)
PYEOF
