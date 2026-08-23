====================================
nteract 0.28 on Apple Silicon
====================================

This repository is a `pixi <https://pixi.sh>`_-managed build harness that
revives `nteract <https://nteract.io>`_ ``0.28.0`` -- the last version of
nteract's Electron desktop app built on the classic Jupyter kernel/messaging
protocol -- as a native ``arm64`` application on Apple Silicon Macs.

Why
===

Modern nteract (``2.x``) replaced its Jupyter kernel/protocol backend with a
new runtime engine called ``runtimed``, and no longer talks to Jupyter
kernels the traditional way. nteract ``0.28`` is the last version that does,
which makes it useful as a lightweight desktop client for testing Jupyter
kernels directly -- including remote kernels launched via `sshpyk
<https://github.com/nteract/sshpyk>`_.

The problem: nteract ``0.28`` was built against **Electron 7**, which
predates Apple Silicon support entirely (Electron added ``arm64`` macOS
support in v11). The app also depends on ``zeromq`` for Jupyter's
ZeroMQ-based wire protocol, and the version it was built against turns out
to be fundamentally incompatible with modern Electron for a much more
specific reason than just "old code" -- see below.

This repository does **not** modify nteract's upstream source in place.
Instead, ``pixi run checkout`` clones the exact ``v0.28.0`` tag into
``nteract-0.28/``, and every change described below is applied by scripts in
``scripts/``, driven by pixi tasks in ``pixi.toml``. The scripts are
idempotent -- safe to rerun, and each checks for its own prior application
before touching anything.

What was changed, and why
==========================

1. Electron 7.3.3 -> 13.6.9
---------------------------

Three version pins (root ``package.json``, ``applications/desktop``,
``packages/mythic-windowing``) were bumped from ``7.3.3``/``7.3.2`` to
``13.6.9``. Electron 13 was chosen deliberately, not just "a recent
version": Electron 14 removed the built-in ``remote`` module entirely, and
staying at 13 kept the ``@electron/remote`` migration (below) a drop-in
polyfill rather than a full IPC rewrite.

2. ``@electron/remote`` migration
----------------------------------

Electron's built-in ``remote`` module has been off by default
(``enableRemoteModule: false``) since Electron 10, and was removed outright
in Electron 14. nteract ``0.28`` used it in **seven** places -- one
``require("electron").remote`` (``auth.ts``) and six ES-style
``import { remote } from "electron"`` (which a naive grep for the
``require()`` form completely misses -- a real gap discovered mid-project).

All seven were migrated to the ``@electron/remote`` polyfill package. One of
those seven (``by-menu/file.tsx``) turned out to be loaded in **both** the
main and renderer bundles, and ``@electron/remote``'s renderer entry point
throws immediately if evaluated in the main process -- so all six ES-import
sites use a process-type guard rather than a static import::

    const remote = process.type === "renderer" ? require("@electron/remote") : undefined;

``main/index.ts`` also had a one-line workaround --
``app.allowRendererProcessReuse = false;`` -- with a comment explicitly
noting it was "to be removed in electron@11." That line was read at first as
dead code to delete. It wasn't: Electron 11 didn't just deprecate the
*flag*, it made the *behavior it used to disable* permanent and mandatory
(see zeromq migration, below, for why that mattered).

3. ``contextIsolation: false``
-------------------------------

Electron 12 flipped ``contextIsolation``'s default to ``true``. nteract
``0.28`` relies on ``nodeIntegration: true`` giving the renderer direct
``require()``/Node access (it is not a contextBridge-based app), so both
``BrowserWindow``s that set ``nodeIntegration: true`` (``launch.ts`` for the
main notebook window, ``auth.ts`` for the GitHub OAuth popup) explicitly set
``contextIsolation: false`` alongside it, to preserve Electron 7-era
renderer behavior.

4. zeromq ``5`` -> ``6``, and a hand-written ``jmp`` compatibility shim
-------------------------------------------------------------------------

This was the largest single piece of work, and the reason it was necessary
is specific and not just "the code is old":

nteract's Jupyter transport goes through ``jmp`` (unmaintained since 2020,
last published version ``2.0.0``), which hard-pins ``zeromq@5`` -- a
``nan``-based native addon, not context-aware. Once Electron 11's mandatory
renderer-process-reuse behavior kicked in (see above), Electron **refuses to
load non-context-aware native modules in a renderer process at all**
(`electron/electron#18397
<https://github.com/electron/electron/issues/18397>`_), and nteract loads
``zeromq`` directly in the renderer. There is no flag or workaround for
this in any Electron 11+; it is a hard, permanent wall.

Separately, and independently: ``zeromq@5`` also cannot be *compiled*
against Node >= 21's V8 headers at all, due to a V8 embedder API change
(``Object::GetInternalField`` returning ``Local<Data>`` instead of
``Local<Value>``). This is `zeromq/zeromq.js#592
<https://github.com/zeromq/zeromq.js/issues/592>`_, closed by the
maintainers as **wontfix**. This only affects builds against a *host* Node
runtime -- Electron 13 itself bundles a V8 old enough to predate the
change -- but it meant the toolchain in this repo builds native modules
directly against Electron's headers (see ``zmq_shared``/``.npmrc`` notes
below) rather than the host Node.

Both problems trace back to the same root: ``zeromq@5`` is permanently
incompatible with a modern Electron renderer, for reasons with no
workaround. The fix is ``zeromq@6``, which uses ``node-addon-api`` (N-API)
instead of ``nan`` -- context-aware by construction, so the renderer
restriction above does not apply to it at all. This was verified directly,
not assumed: see the "regression probe" section below.

``jmp`` itself has not been updated to zeromq 6's API (a completely
different shape -- class-per-socket-type instead of a generic
``Socket(type)`` constructor, async/iterator-based receive instead of
EventEmitter ``"message"`` events, ``routingId`` instead of ``identity``,
etc.), and is unlikely to be. Rather than fork the whole package, ``jmp``'s
``index.js`` is patched in place (``scripts/87-patch-jmp.sh``) to replace
only its socket-construction internals with a compatibility shim that
implements the old v5-style ``Socket`` surface (``connect``, ``bindSync``,
``subscribe``, ``send``, EventEmitter ``"message"``/lifecycle events) on top
of zeromq 6 sockets internally. ``jmp``'s own ``Message`` encode/decode
logic, HMAC signing, and its ``Socket.prototype.send``/``on``/``once``
overrides are **untouched** -- they operate purely on the EventEmitter
surface and don't care what's underneath.

The shim supports every socket type actually exercised by this app:
``dealer``/``sub`` (nteract itself, as a Jupyter *client*) and
``router``/``pub``/``rep`` (needed by ``jp-kernel``, the wire-protocol
implementation used by the bundled ``ijavascript`` kernel, which plays the
*server* role on all five channels including heartbeat). ``req``/``pair``/
``push``/``pull`` are mapped too, for completeness, though not currently
exercised.

Building zeromq 6 itself required three more independent fixes, all in
``.npmrc`` inside ``applications/desktop`` (written by
``scripts/86-add-zeromq6.sh``):

- ``zmq_shared=true`` -- zeromq 6's default build fetches ``libzmq`` via
  ``vcpkg``, but the specific vcpkg baseline commit it pins is
  incompatible with vcpkg's current self-bootstrapped binary (a real,
  current upstream packaging bug, confirmed to still be broken in the
  latest ``6.6.0`` release). ``zmq_shared=true`` skips vcpkg entirely and
  uses a system ``libzmq`` instead, found via ``pkg-config`` -- provided
  by the ``zeromq`` conda-forge package in this project's own
  ``pixi.toml``, not a separately-installed Homebrew dependency.
- ``macosx_deployment_target=11.0`` -- zeromq 6's own ``CMakeLists.txt``
  passes a string (``"10.15"``) as the default to CMake's ``option()``,
  which is boolean-only. CMake silently coerces this to ``OFF``, which
  then reaches clang literally as ``-mmacosx-version-min=OFF``. ``11.0``
  (Big Sur) is used as an explicit override -- also a deliberately correct
  floor, since no Apple Silicon Mac ever shipped with an earlier macOS.
- ``build_from_source=true`` -- forces the from-source path rather than
  attempting (and failing) to fetch a prebuilt binary.

5. Miscellaneous toolchain-age fixes
--------------------------------------

Two more fixes, unrelated to Electron or zeromq specifically, just other
places this six-year-old toolchain collides with a modern one:

- **webpack 4 vs. OpenSSL 3**: webpack calls ``crypto.createHash('md4')``
  for module hashing; OpenSSL 3 (default since Node 17) dropped MD4 from
  its default provider. Fixed with ``NODE_OPTIONS=--openssl-legacy-provider``
  around the webpack build step.
- **the project's own bundled ``node-gyp``**: a 2020-vintage copy that
  crashes outright under Node 22 (unrelated to any Electron/arch concern).
  Worked around throughout by using ``--ignore-scripts`` to defer native
  compilation to explicitly-targeted steps (``@electron/rebuild`` for
  zeromq5-era work; direct, scoped ``node script/install.js`` invocations
  for zeromq6) rather than letting a bare ``yarn install`` attempt it.

Prerequisites
=============

- `pixi <https://pixi.sh>`_ installed
- Apple Silicon Mac (this ``pixi.toml`` targets ``osx-arm64`` only)

Quick start
===========

.. code-block:: bash

    pixi install
    pixi run build-all       # checkout through a quick boot check
    pixi run boot-debug      # launch interactively, with DevTools access

Everything is also runnable one task at a time -- see the task reference
below. Because each pixi task only depends on (and reruns) what's actually
upstream of it, running a single later task will pull in and rerun anything
it depends on that hasn't already succeeded; already-applied source patches
detect this and skip themselves rather than reapplying.

How to debug it
================

The app has **two** windows at startup: a small splash screen
(``splash.html``) and the real notebook window (``index.html``). Splash
only closes once three independent conditions all resolve (environment
prep, a kernel-specs scan, and a ``"react-ready"`` signal from the
renderer) -- if the app appears to hang with just a splash screen visible,
that gate is the first thing worth suspecting.

Attaching DevTools
------------------

.. code-block:: bash

    pixi run boot-debug

This launches with ``--remote-debugging-port=9222`` and does **not**
auto-terminate (unlike ``boot-smoke-test``, which auto-kills after 25s and
is meant only as a quick pass/fail check). With the app running, open
**Chrome** (not Safari) to::

    http://localhost:9222

This lists the inspectable pages -- click through to open real DevTools
attached to either ``index.html`` or ``splash.html``. If the DevTools panel
opens too narrow to show the full tab strip, look for a ``»`` overflow icon
next to the visible tabs (Elements/Console/etc.) rather than assuming a
panel like Sources isn't available.

Two things worth knowing about this Console, learned the hard way:

- **Sourcemap load failures are almost always harmless.** Chromium refuses
  to fetch sourcemaps over ``file://`` for unrelated reasons; a
  ``DevTools failed to load source map`` warning does not mean the
  underlying module failed to load or execute.
- **Kernel *process* errors show up here, not in the main-process
  terminal**, once a kernel actually launches -- ``ijavascript``/
  ``jp-kernel`` runtime errors are piped to this console with a
  ``>>>> Logging kernel ... <<<<`` banner.

Main-process log
-----------------

Conversely, anything that happens in Electron's **main** process --
including startup sequencing, the readiness-gate diagnostics below, and
GPU/renderer-crash notices -- only appears in the terminal running
``pixi run boot-debug``, never in the renderer DevTools Console. When in
doubt about which process something belongs to, check both.

Readiness-gate diagnostics
----------------------------

``scripts/98-add-diagnostic-logging.sh`` permanently instruments the four
observables that gate splash closing (``electronReady$``, ``prepareEnv``,
``fullAppReady$``, ``kernelSpecs$``, and the final combined
``windowReady$``/``"react-ready"`` signal) with ``electron-log`` calls, each
printing a ``DIAG: ...`` line to the main-process terminal the moment it
fires. This is applied unconditionally as part of the normal build (it is
cheap and harmless), so if splash ever hangs again, the very first thing to
check is which ``DIAG:`` line is missing from the boot log -- that tells
you exactly which of the four gates never resolved, without needing to
re-instrument anything.

Isolating a native-module problem
-------------------------------------

If something in the zeromq6/``jmp`` layer specifically is suspected (rather
than the app more broadly), the regression probe (``pixi run
probe-test-jmp-renderer``, or any earlier probe step) reproduces the same
layer in complete isolation from the rest of the app -- much faster to
iterate on than the full pipeline.

Pixi task reference
======================

Main pipeline (Electron bump + zeromq6 migration)
----------------------------------------------------

Run in this order; each depends on the previous.

.. list-table::
   :header-rows: 1

   * - Task
     - What it does
   * - ``checkout``
     - Clones ``nteract/archived-desktop-app`` at tag ``v0.28.0`` into ``nteract-0.28/`` (idempotent -- skips if already present, and warns if the checked-out tag doesn't match).
   * - ``inventory``
     - Read-only recon: confirms the checkout's Electron pins, ``remote`` usage, and other assumptions this pipeline depends on still hold, before anything is touched.
   * - ``bump-electron-pins``
     - Bumps the three Electron version pins to ``13.6.9``, adds ``@electron/remote`` as a dependency, regenerates the lockfile (fetch-only, ``--ignore-scripts``).
   * - ``patch-remote-context-isolation``
     - Patches ``main/index.ts`` (drops ``allowRendererProcessReuse``, adds ``@electron/remote/main`` init), ``launch.ts`` and ``auth.ts`` (``contextIsolation: false`` + remote ``enable()``).
   * - ``patch-remote-imports``
     - Patches the six ES-import ``remote`` usages found via broader recon (see "What was changed" above) with the process-type guard.
   * - ``add-diagnostic-logging``
     - Instruments the splash-readiness-gate observables in ``main/index.ts`` with ``DIAG:`` log lines (see "How to debug it" above).
   * - ``add-zeromq6``
     - Adds ``zeromq@6.6.0`` as a direct dependency, writes ``.npmrc`` (``zmq_shared``, ``macosx_deployment_target``), fetches sources only.
   * - ``patch-jmp``
     - Restores ``jmp`` to a pristine install, then patches its socket internals with the zeromq6 compatibility shim.
   * - ``build-zeromq6``
     - Builds zeromq6 directly (bypassing yarn/npm orchestration, to avoid re-triggering unrelated whole-tree rebuilds), confirms the addon and ``jmp`` both load.
   * - ``install-electron-runtime``
     - Installs the actual Electron 13 runtime binary (separate from header-only rebuild steps -- easy to lose track of, see script comments).
   * - ``webpack-build``
     - Builds both bundles (``lib/webpacked-main.js``, ``lib/app.js``) with the OpenSSL legacy-provider workaround.

Launch / debug
------------------

.. list-table::
   :header-rows: 1

   * - Task
     - What it does
   * - ``boot-smoke-test``
     - Launches the app, runs 25s, auto-terminates. Quick pass/fail check, not for active debugging.
   * - ``boot-debug``
     - Launches with remote debugging enabled, no auto-kill. Use this for anything beyond "does it start."
   * - ``build-all``
     - The whole pipeline above, through ``boot-smoke-test``.

Standalone diagnostics
--------------------------

.. list-table::
   :header-rows: 1

   * - Task
     - What it does
   * - ``debug-shell-env``
     - Tests ``shell-env`` (used by ``prepare-env.ts`` to inherit the user's login-shell ``PATH``) in isolation, with a self-contained timeout.

zeromq6 / ``jmp`` regression probe
---------------------------------------

Fully isolated from the real app -- a separate scratch project
(``.scratch-v6/``) that verifies the native-module layer on its own.
Useful for re-checking this specific layer quickly, without running the
full pipeline above.

.. list-table::
   :header-rows: 1

   * - Task
     - What it does
   * - ``probe-clean``
     - Resets ``.scratch-v6/``.
   * - ``probe-init``
     - Initializes a scratch project pinned to ``zeromq@6.6.0`` directly.
   * - ``probe-build-zeromq6``
     - Builds zeromq6 against the host Node ABI.
   * - ``probe-test-zeromq6-host``
     - Round-trips a real message over TCP under plain Node.
   * - ``probe-test-zeromq6-renderer``
     - The test that actually matters: loads and round-trips zeromq6 inside a real Electron **renderer** process -- the exact scenario that permanently breaks zeromq5.
   * - ``probe-add-jmp``
     - Adds ``jmp@2.0.0`` on top of the already-proven zeromq6 build.
   * - ``probe-patch-jmp``
     - Applies the same compatibility shim used in the real app.
   * - ``probe-test-jmp-host``
     - A full signed ``Message`` round-trip (encode -> wire -> decode -> HMAC verify) under plain Node.
   * - ``probe-test-jmp-renderer``
     - The same signed round-trip, inside a real Electron renderer.

A note on script filenames
==============================

Task names in ``pixi.toml`` are the stable, documented interface -- use
this README or ``pixi task list`` as the reference, not the script
filenames. The files under ``scripts/`` retain the numeric prefixes they
were given during development, which reflect the order pieces were
*discovered* (e.g. ``85-patch-remote-imports.sh`` was written after
``98-add-diagnostic-logging.sh``, not before), not the order they now run
in. They were deliberately left as-is during this cleanup rather than
renumbered, to avoid risking a transcription error in a pipeline that took
a great deal of iteration to get right.

Known limitations / next steps
==================================

- Verified end-to-end with the bundled ``ijavascript`` (Node.js) kernel
  only, which exercises ``jp-kernel``'s *server*-side socket usage
  (``bindSync``, ``router``/``pub``/``rep``). A local Python kernel and a
  remote kernel launched via ``sshpyk`` -- the original motivating use
  case -- exercise only the simpler, already-independently-proven
  *client*-side path (``connect``, ``dealer``/``sub``), but have not yet
  been tested with a real kernel on the other end.
- No ``electron-builder`` packaging into a distributable ``.app`` has been
  attempted yet -- everything so far runs via ``electron .`` in dev mode.
