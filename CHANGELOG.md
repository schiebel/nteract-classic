# Changelog

A dated record of what's been done on this project, at a coarser grain
than the day-to-day debugging narrative. See `README.rst` for the
technical "what and why" of each change, and `TROUBLESHOOTING.md` for a
quick lookup of specific error messages hit along the way.

Dates below are grounded in actual build-log/screenshot timestamps
observed during development, not reconstructed from memory.

## 2026-08-25 — Linux support

### Added
- `linux-64` added to `pixi.toml`'s `platforms`, solved and locked
  independently from `osx-arm64`.
- `[target.linux-64.dependencies]`: `gtk3`, `nss`, `xorg-libxscrnsaver`,
  `xorg-libxtst`, `at-spi2-core`, `libuuid`, `libsecret`, `patchelf` — the
  GTK/NSS/X11 runtime libraries Electron needs to launch on Linux at all,
  provided via conda-forge rather than requiring a separate manual
  system-package install.
- `scripts/93-patch-electron-rpath-linux.sh` — patches RPATH into every
  file under Electron's `dist/` directory via `patchelf --add-rpath`,
  called from `92-install-electron-runtime.sh` and the two
  Electron-launching probe scripts. Deliberately chosen over
  `LD_LIBRARY_PATH` (which is process-wide and would leak into launched
  Jupyter kernel subprocesses running against unrelated Python
  environments).

### Verified
- Full build pipeline (`pixi run build`) succeeds on Linux (a
  RHEL/Rocky-family shared cluster node), from a fresh checkout.
- `pixi run boot-debug` launches successfully; Electron's binary links
  correctly against the conda-forge-provided GTK/NSS libraries (confirmed
  via `patchelf --print-rpath`, showing the pixi environment's lib path
  correctly appended to Electron's own existing `$ORIGIN` entry, not
  replacing it).
- Real kernel execution confirmed (`ijavascript`/Node.js kernel) — same
  bar as the macOS verification, not just "the window opened."

## 2026-08-23 – 2026-08-24 — sshpyk, clean-checkout, and local Python kernel testing

### Added
- `kernel-test` pixi feature/environment (`python`, `ipykernel`), fully
  separate from the main build environment.
- `python-kernel-register` / `python-kernel-verify-discovery` /
  `python-kernel-clean` tasks — register and verify a fully-sandboxed,
  throwaway test kernel. Every relevant Jupyter env var (`JUPYTER_PATH`,
  `JUPYTER_CONFIG_DIR`, `JUPYTER_DATA_DIR`, `JUPYTER_RUNTIME_DIR`,
  `IPYTHONDIR`) is redirected into `.jupyter-sandbox/` inside the repo;
  nothing outside it is read or written, and nothing here is ever visible
  to Jupyter tools running outside this project.
- `boot-debug-python` task — same as `boot-debug`, with the sandboxed
  kernel additionally discoverable, so discovery can be tested with and
  without it present.
- "Using nteract-classic with real kernels" section in `README.rst`:
  concrete, sourced instructions for registering a normal local kernel
  (`ipykernel install --user`) and a remote kernel via `sshpyk`
  (`sshpyk.kernel.add`).

### Verified
- A genuinely clean checkout (not just an incremental rerun) builds and
  boots successfully — meaningful confirmation given how many of the
  fixes below were specifically about idempotency across exactly this
  scenario.
- `sshpyk` remote-kernel registration and execution confirmed working end
  to end — the original motivating use case for this whole project.
- Real `ipykernel` execution confirmed, both discovery (via
  `kernelspecs.findAll()`, the exact mechanism `kernel-specs.ts` uses) and
  actual code execution. Notable as the stronger of the two kernel tests:
  unlike `ijavascript`'s `jp-kernel`, which shares the project's own `jmp`
  compat shim, `ipykernel` uses `pyzmq` — a completely independent,
  unmodified, real-world kernel implementation.

## 2026-08-22 – 2026-08-23 — Initial Apple Silicon revival

### Added
- Full pixi-managed build harness: `checkout`, `inventory`, and the
  staged patch-script pipeline (`bump-electron-pins`,
  `patch-remote-context-isolation`, `patch-remote-imports`,
  `add-diagnostic-logging`).
- Electron `7.3.3` → `13.6.9` across all three version pins.
- `@electron/remote` migration across all seven usage sites (one
  CommonJS, six ES-import — the latter found via broader recon after the
  CommonJS-only check initially missed them).
- `contextIsolation: false` added alongside existing `nodeIntegration:
  true` windows, to preserve Electron 7-era renderer behavior.
- zeromq `5` → `6` migration, including a hand-written `jmp` compatibility
  shim (`scripts/87-patch-jmp.sh`) implementing the old v5 `Socket` API
  surface on top of zeromq 6/N-API internals — `dealer`/`router`/`sub`/
  `pub`/`rep`/`req`/`pair`/`push`/`pull` all mapped.
- `.npmrc`-based zeromq 6 build configuration (`zmq_shared`,
  `macosx_deployment_target`, `build_from_source`) routing around a stale
  vcpkg baseline pin in zeromq.js `6.6.0`'s own `CMakeLists.txt`.
- Readiness-gate diagnostic logging (`DIAG:` lines) instrumented into the
  four observables gating splash-screen closing.
- The zeromq6/`jmp` regression probe (`.scratch-v6/`), fully isolated from
  the real app — used throughout to verify the native-module layer before
  ever wiring changes into the real application.

### Fixed
See `README.rst`'s "What was changed, and why" for full technical detail
on each of these; listed here for a dated record:
- `zeromq@5` cannot load in an Electron renderer at all once Electron 11's
  renderer-process-reuse became mandatory (electron/electron#18397) — the
  root cause that made the zeromq 6 migration necessary in the first
  place, not merely desirable.
- `zeromq@5` cannot compile against Node ≥21's V8 headers
  (zeromq/zeromq.js#592, upstream wontfix).
- Six ES-import `remote` usages missed by an initial CommonJS-only recon
  pass.
- `@electron/remote`'s renderer entry point throwing when evaluated in the
  main process (one file loaded into both bundles) — fixed with a
  `process.type === "renderer"` guard.
- webpack 4's `crypto.createHash('md4')` call incompatible with OpenSSL 3
  (Node ≥17 default) — `NODE_OPTIONS=--openssl-legacy-provider`.
- The project's own bundled `node-gyp` (2020-vintage) crashing under
  Node 22, unrelated to Electron/architecture — worked around via scoped
  `--ignore-scripts` installs throughout.
- A stale vcpkg baseline commit pinned in zeromq.js `6.6.0`'s
  `CMakeLists.txt`, incompatible with vcpkg's current self-bootstrapped
  binary — routed around via `zmq_shared=true` (system `libzmq` via
  `pkg-config`) rather than waiting on an upstream fix.
- A string passed as a CMake `option()` default in zeromq.js's own
  `CMakeLists.txt`, silently coerced to `OFF` and reaching clang as
  `-mmacosx-version-min=OFF` — fixed via an explicit
  `macosx_deployment_target` override.
- `jp-kernel` (used by the bundled `ijavascript` kernel) requiring
  `jmp.zmq.createSocket()` and `router`/`pub`/`rep`/`bindSync` support —
  a second, server-side consumer of the `jmp` shim beyond the
  client-only path `enchannel-zmq-backend` needed, discovered only once
  a real kernel was actually exercised end to end.

### Verified
- Real kernel execution confirmed on Apple Silicon: both the bundled
  `ijavascript`/Node.js kernel and a real `ipykernel`/Python kernel,
  code executing and producing real output.
