# Troubleshooting

A lookup table of specific error messages and symptoms hit during this
project's development, organized so you can search for the exact text
you're seeing. For the full technical story behind any of these, see
`README.rst`; for the general conventions that prevent a lot of these
categories of bug, see `CONTRIBUTING.md`.

## Build-time: zeromq / native modules

### `static assertion failed due to requirement 'std::is_base_of<v8::Value, v8::Data>::value'`
Also seen as: build failing deep inside `nan_callbacks_12_inl.h`.

**Cause:** `zeromq@5`'s `nan`-based bindings cannot compile against Node
≥21's V8 headers at all — a V8 embedder API change
(`GetInternalField` now returns `Local<Data>`, not `Local<Value>`).
Upstream: [zeromq/zeromq.js#592](https://github.com/zeromq/zeromq.js/issues/592),
closed **wontfix**.

**Fix:** Not fixable for `zeromq@5`. This project migrated to `zeromq@6`
(N-API-based) entirely because of this. If you're building against
Electron's own headers rather than a host Node ≥21, you may not hit this
at all — Electron 13's bundled V8 predates the change.

---

### `Loading non-context-aware native module in renderer: '.../zeromq/build/Release/zmq.node', but app.allowRendererProcessReuse is true`

**Cause:** `zeromq@5` is not context-aware (`nan`-based, not N-API), and
Electron has refused to load non-context-aware native modules in a
renderer process at all since v11, with no workaround. This is a hard
architectural wall, not something the local build config can route
around. Upstream: [electron/electron#18397](https://github.com/electron/electron/issues/18397).

**Fix:** Migrate to `zeromq@6` (N-API, context-aware by construction).
See `README.rst` §4 and the `jmp` compatibility shim
(`scripts/87-patch-jmp.sh`).

---

### `zmq.createSocket is not a function`

**Cause:** The `jmp` compatibility shim's exported `zmq` stub only
implemented what `enchannel-zmq-backend` (the app's client-side
consumer) needed. `jp-kernel` (used by the bundled `ijavascript` kernel,
playing the *server* role) separately calls `jmp.zmq.createSocket()` and
needs `router`/`pub`/`rep` socket types plus `bindSync` — none of which
the client-only shim provided.

**Fix:** Already fixed in the current `scripts/87-patch-jmp.sh` — the
shim's `ZMQ_CLASS_BY_TYPE` map covers `dealer`/`router`/`sub`/`pub`/
`rep`/`req`/`pair`/`push`/`pull`, and exports both `createSocket()` and
`socket()` factory functions. If you see this again, the patch likely
didn't apply — check for a `SKIP` line in `patch-jmp`'s output.

---

### `Repository already exists at ~/vcpkg` / `error: while checking out baseline from commit '...', failed to 'git show' versions/baseline.json` / `document schema version 1 is not supported by this version of vcpkg`

**Cause:** zeromq.js `6.6.0`'s own `CMakeLists.txt` pins a hardcoded
vcpkg baseline commit that's incompatible with vcpkg's current
self-bootstrapped binary — a real, current upstream packaging bug (as of
this writing, no newer 6.x release fixes it). This happens **regardless**
of `ZMQ_SODIUM`/`ZMQ_CURVE` settings — vcpkg is invoked unconditionally
whenever `ZMQ_SHARED` is off (the default).

**Fix:** Set `zmq_shared=true` in `.npmrc` (already done by
`scripts/86-add-zeromq6.sh`) — this skips vcpkg entirely and uses a
system `libzmq` via `pkg-config` instead (provided by the `zeromq`
conda-forge package in `pixi.toml`).

---

### `CMake Error: CMake was unable to find a build program corresponding to "Ninja"`

**Cause:** zeromq 6's build system (`cmake-ts`) uses Ninja as its CMake
generator; the older zeromq 5 autotools build never needed it, so it was
never in the toolchain.

**Fix:** Add `ninja` to `pixi.toml`'s `[dependencies]`.

---

### `clang: error: invalid version number in '-mmacosx-version-min=OFF'`

**Cause:** zeromq 6's `CMakeLists.txt` passes a string (`"10.15"`) as the
default value to CMake's `option()`, which is strictly boolean. CMake
silently coerces this to `OFF`, which then reaches clang literally.

**Fix:** Override explicitly via `.npmrc`:
`macosx_deployment_target=11.0`. (macOS-only; this whole code path is
inside `if(APPLE)` in zeromq's `CMakeLists.txt`, confirmed inert on
Linux.)

---

### `No candidates were found for libzmq *.` (pixi solve error)

**Cause:** Wrong conda-forge package name guessed.

**Fix:** The correct package name is `zeromq`, not `libzmq`. Note this
is a different thing from the *npm* package also named `zeromq` — see
the note in `README.rst` if this distinction is confusing; they're
unrelated packages from different ecosystems that happen to share a
name.

## Electron / `@electron/remote`

### `Uncaught TypeError: Cannot read property 'app' of undefined` (or similar, at `native-window.ts` or another `src/` file)

**Cause:** One of the six ES-import-style `remote` usages
(`import { remote } from "electron"`) wasn't patched. `remote` is
`undefined` because Electron has defaulted `enableRemoteModule` to
`false` since v10.

**Fix:** Run `pixi run patch-remote-imports`. If it reports `SKIP` for
any file, the source has diverged from what the script expects — check
that file by hand.

---

### `Error: "@electron/remote" cannot be required in the browser process. Instead require("@electron/remote/main").`

**Cause:** A file using the process-type-guarded `require("@electron/remote")`
pattern is being loaded into the **main** process bundle, not just the
renderer — `@electron/remote`'s renderer entry point throws immediately
if evaluated there, regardless of any guard logic around it that doesn't
correctly detect `process.type`.

**Fix:** Confirm the guard is exactly `process.type === "renderer" ? require("@electron/remote") : undefined` — a plain unconditional `require("@electron/remote")` will always throw when the file is also pulled into the main bundle.

---

### `TypeError: Cannot read property 'dispatch' of undefined` (at `kernel-specs.ts`, referencing `global.store`)

**Cause:** Usually a **downstream symptom**, not an independent bug — an
earlier uncaught exception (commonly the `@electron/remote` error above)
interrupted `main/index.ts`'s synchronous top-level execution before it
reached the line assigning `(global as any).store = store;`. Fix the
earlier exception first; this one often resolves as a side effect.

---

### `Electron failed to install correctly, please delete node_modules/electron and try installing again`

**Cause:** `node_modules/electron/path.txt` is missing. Usually because
an install step used `--ignore-scripts` (correctly, to avoid triggering
some *other* package's broken native build) but that also skipped
Electron's own postinstall script — the thing that actually downloads
the platform/arch binary.

**Fix:** Run Electron's install script explicitly:
`node node_modules/electron/install.js`. Check for `path.txt`
specifically (not just the directory's existence) before assuming
Electron is installed — a broken, incomplete install can leave the
directory present but non-functional.

## Boot / runtime

### App window stays blank; splash screen never closes

**Cause:** One of the four observables gating splash closing
(`electronReady$`, `prepareEnv`, `fullAppReady$`, `kernelSpecs$`, or the
combined `windowReady$`/`"react-ready"` signal) never fired.

**Fix:** `pixi run boot-debug` and read the main-process terminal (not
the DevTools Console — this is main-process code) for `DIAG:` lines.
Whichever expected line is missing tells you exactly which gate is
stuck. See `README.rst`'s "Readiness-gate diagnostics" section.

---

### `DevTools failed to load source map: Could not parse content for .../app.js.map: Unexpected end of JSON input`

**Cause:** Chromium refuses to fetch sourcemaps over `file://` for
unrelated reasons.

**Fix:** Nothing — this is routine noise in this app, not a sign
anything failed to load or execute.

---

### DevTools shows "The tab is inactive" / seemingly wrong content

**Cause:** Attached to the wrong DevTools window — likely the bare CDP
landing page (`http://localhost:9222/`, titled "Inspectable
WebContents") rather than a specific page's actual DevTools instance.

**Fix:** From `http://localhost:9222/`, click through to the specific
`index.html` (or `splash.html`) link — this opens a *new* window/tab
with real DevTools attached. Confirm by checking the title bar reads
something like `DevTools - file:///.../index.html`, not
`127.0.0.1:9222`.

## Tooling / cross-platform

### `yarn install` reports `success Already up-to-date.` right after you manually deleted something under `node_modules`

**Cause:** Yarn trusts an internal integrity marker rather than checking
real disk state.

**Fix:** Add `--check-files` to force a real check.

---

### `npm error code ERESOLVE` / peer dependency conflict, even with `--no-save`

**Cause:** npm's default resolver is stricter than yarn v1's. This
project has a pre-existing peer-dependency mismatch
(`@typescript-eslint/eslint-plugin` vs. `parser`) that yarn has always
tolerated as a warning but npm hard-fails on.

**Fix:** Use `yarn install` instead of `npm install` for anything
touching the whole dependency tree.

---

### `timeout: command not found` (macOS)

**Cause:** `timeout` is GNU coreutils, not part of macOS's default BSD
userland.

**Fix:** Either add `coreutils` to `pixi.toml`'s `[dependencies]`, or (for
a one-off Node script) use a self-contained `setTimeout`-based guard
instead of relying on the external binary at all.

---

### `Cannot solve the request because of: ... python 3.11.* ... conflicts with ... python 3.12.*` (pixi)

**Cause:** A `[feature.X.dependencies]` table **composes with** the base
`[dependencies]` table rather than replacing it — giving a feature its
own, different version constraint for something already pinned at the
base level produces an unsatisfiable solver conflict.

**Fix:** Match whatever the base `[dependencies]` table already pins,
rather than introducing an independent constraint.

## Linux-specific

### `error while loading shared libraries: libnss3.so: cannot open shared object file` (or `libatk-1.0.so.0`, `libgtk-3.so.0`, etc.)

**Cause:** Electron's binary needs a handful of system GTK3/NSS/X11
libraries to launch at all on Linux — a generic, extremely common
failure for *any* Electron app on Linux, not specific to this project.

**Fix:** This project provides these via conda-forge
(`[target.linux-64.dependencies]` in `pixi.toml`: `gtk3`, `nss`,
`xorg-libxscrnsaver`, `xorg-libxtst`, `at-spi2-core`, `libuuid`,
`libsecret`), plus RPATH patching (`patchelf`, via
`scripts/93-patch-electron-rpath-linux.sh`) so Electron's own pre-built
binary — which has no built-in awareness of the pixi environment's
library path — can actually find them. If you're still seeing this after
`pixi install`, check whether the RPATH patch actually ran: 
`patchelf --print-rpath node_modules/electron/dist/electron` should show
your pixi environment's `lib` directory appended to Electron's own
existing `$ORIGIN` entry.

---

### `libva error: vaGetDriverNameByIndex() failed with unknown libva error, driver_name = (null)`

**Cause:** Chromium's video-acceleration (hardware video decode) probe
failing gracefully on a machine without GPU hardware-decode drivers —
common on servers, VMs, and cluster nodes.

**Fix:** Nothing — cosmetic, unrelated to this project. Same category as
macOS's `sysctlbyname for kern.hv_vmm_present failed` noise.
