====================
nteract-classic
====================

    nteract's classic Jupyter kernel/protocol desktop client, revived and
    kept building on current platforms.

**Current status:** verified working on Apple Silicon macOS (``osx-arm64``)
and Linux (``linux-64``) -- see `5. Linux support`_ below for what that
verification actually covers.

This repository is a `pixi <https://pixi.sh>`_-managed build harness that
revives `nteract <https://nteract.io>`_ ``0.28.0`` -- the last version of
nteract's Electron desktop app built on the classic Jupyter kernel/messaging
protocol -- as a natively-built application on a modern toolchain.

Why
===

Modern nteract (``2.x``) replaced its Jupyter kernel/protocol backend with a
new runtime engine called ``runtimed``, and no longer talks to Jupyter
kernels the traditional way. nteract ``0.28`` is the last version that does,
which makes it useful as a lightweight desktop client for testing Jupyter
kernels directly -- including remote kernels launched via `sshpyk
<https://github.com/casangi/sshpyk>`_, confirmed working end to end (see
`Using nteract-classic with real kernels`_ below).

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
``require()`` form completely misses -- a real gap discovered mid-project;
``pixi run inventory`` checks for both forms now, see the task reference
below).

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

.. note::

   **A lesson from getting this patch itself wrong once already:**
   ``scripts/85-patch-remote-imports.sh`` was originally written as a
   two-stage transform (pristine import -> intermediate
   ``import * as remote from "@electron/remote"`` -> final process-type
   guard), because the guard requirement was discovered *after* the first
   version had already been written and applied. The corrected version only
   knew how to upgrade the intermediate form -- it had no path from a
   genuinely pristine checkout straight to the final guarded form. The first
   time ``nteract-0.28`` ended up pristine again on this specific patch, the
   script silently ``SKIP``-ped all six files instead of patching them, and
   the app crashed with the exact original error. The script now transforms
   pristine source directly to the final form in one step -- the general
   lesson being: an idempotent patch script needs a direct path from
   *any* prior state (especially the true starting state) to the desired
   end state, not just a chain of upgrades between states it happened to
   pass through during development.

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
this in any Electron 11+; it is a hard, permanent wall, and it is **not**
architecture-specific -- it applies to any modern Electron on any
platform, confirmed on both macOS and Linux in this repo.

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
not assumed: see the regression probe tasks in the task reference below.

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
  ``pixi.toml``, not a separately-installed Homebrew dependency. This fix
  is platform-independent and was needed identically on Linux.
- ``macosx_deployment_target=11.0`` -- zeromq 6's own ``CMakeLists.txt``
  passes a string (``"10.15"``) as the default to CMake's ``option()``,
  which is boolean-only. CMake silently coerces this to ``OFF``, which
  then reaches clang literally as ``-mmacosx-version-min=OFF``. ``11.0``
  (Big Sur) is used as an explicit override -- also a deliberately correct
  floor, since no Apple Silicon Mac ever shipped with an earlier macOS.
  This entire ``option()`` block sits inside ``if(APPLE)`` in zeromq's own
  ``CMakeLists.txt`` -- confirmed genuinely inert on Linux, not just
  assumed harmless, so it's left unconditional in ``.npmrc`` on both
  platforms.
- ``build_from_source=true`` -- forces the from-source path rather than
  attempting (and failing) to fetch a prebuilt binary.

5. Linux support
-------------------

Verified on a specific target -- a shared compute-cluster node running a
RHEL/Rocky-family distribution -- not exhaustively across every Linux
distro. The mechanisms below are general, but "verified on Linux" here
means "verified on this one configuration," the same calibration this
project has tried to apply everywhere else.

**Platform declaration.** ``pixi.toml``'s ``platforms`` list includes both
``osx-arm64`` and ``linux-64``; pixi solves and locks each independently.
Every package already in the base ``[dependencies]`` table (``nodejs``,
``yarn``, ``python``, ``cmake``, ``make``, ``pkg-config``, ``clang``,
``clangxx``, ``git``, ``coreutils``, ``ninja``, ``zeromq``) resolved on
``linux-64`` with no changes needed -- if anything, conda-forge's Linux
builds tend to be more reliably available than its ``osx-arm64`` ones.

**GTK/NSS/X11 runtime libraries.** Electron on Linux needs a handful of
system GUI libraries present at runtime to launch at all -- this is a
generic, extremely common category of failure for *any* Electron app on
Linux (``error while loading shared libraries: libnss3.so: ...``), not
specific to this project. Rather than requiring these as a separate,
manual, outside-of-pixi system-package install, they're provided as
ordinary conda-forge packages, scoped so they never affect the macOS
build::

    [target.linux-64.dependencies]
    gtk3 = "*"
    nss = "*"
    xorg-libxscrnsaver = "*"
    xorg-libxtst = "*"
    at-spi2-core = "*"
    libuuid = "*"
    libsecret = "*"
    patchelf = "*"

**RPATH, not ``LD_LIBRARY_PATH``.** Electron's own binary is fetched
pre-built (from Electron's own CI, not compiled by conda-forge), so it has
no built-in awareness of the pixi environment's library path. The obvious
fix -- setting ``LD_LIBRARY_PATH`` before launching Electron -- was
deliberately **not** used: it's a process-wide environment variable,
inherited by every child process Electron spawns, including launched
Jupyter kernels. A kernel running against a completely different
Python/conda/mamba environment would inherit the pixi environment's NSS/
GTK library path too, risking exactly the kind of cross-environment
library contamination this project went to real lengths to avoid
elsewhere (see the sandboxed kernel-testing work in `Using nteract-classic
with real kernels`_). RPATH, baked directly into Electron's own ELF
binaries via ``patchelf --add-rpath``, only ever affects Electron's own
dynamic linking -- it's a property of the file, not the environment, so
it never propagates to a spawned kernel process. It also survives into a
future ``electron-builder``-packaged ``.app``, where there would be no
pixi script around to set an env var before launch at all.

The patch is applied once, right after Electron's binary is downloaded
(``scripts/93-patch-electron-rpath-linux.sh``, called from
``scripts/92-install-electron-runtime.sh`` and the two Electron-launching
probe scripts), via ``patchelf --add-rpath "$CONDA_PREFIX/lib"`` applied
to every file under Electron's ``dist/`` directory (non-ELF files --
locale data, ``.pak`` resources -- are skipped silently; the loop is a bit
slow given the sheer file count, but only runs once per fresh install).
Confirmed to append to Electron's own existing ``$ORIGIN`` rpath entry
rather than replacing it::

    $ patchelf --print-rpath node_modules/electron/dist/electron
    $ORIGIN:/path/to/.pixi/envs/default/lib

**End-to-end verification.** Beyond the app simply launching, a real
kernel (the bundled ``ijavascript``/Node.js kernel) was executed
successfully on Linux, the same bar applied on macOS -- not just "the
window opened," but real code producing real output.

6. Miscellaneous toolchain-age fixes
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
- Apple Silicon macOS, or a Linux ``x86_64`` machine (this ``pixi.toml``
  targets ``osx-arm64`` and ``linux-64``)
- On Linux specifically: an actual display available at launch time
  (a normal desktop session, or something like ``Xvfb`` on a headless
  machine) -- the GTK/NSS library work above gets Electron's binary to
  *link* correctly, but it still needs somewhere to render a window

Quick start
===========

.. code-block:: bash

    pixi install
    pixi run build           # checkout through webpack build, no GUI launch
    pixi run boot-debug      # launch interactively, with DevTools access

Everything is also runnable one task at a time -- see the task reference
below. **Important to understand how this actually works:** pixi itself has
no notion of a task having "already succeeded." Since none of these tasks
declare ``inputs``/``outputs``, running *any* task always re-walks and
reruns its **entire** dependency chain from ``checkout`` onward, every
single time. What makes this cheap in practice is that each *script*
checks for its own prior application and skips itself when appropriate
(printed as ``OK ... already patched (skipping, idempotent)``) -- the
idempotency lives in the scripts, not in pixi's task graph. Keep this in
mind if you ever write a new patch script: it needs to handle being run
against a genuinely pristine checkout correctly, not just against whatever
intermediate state existed while you were developing it (see the note in
`2. @electron/remote migration`_ above for a case where this went wrong).

Using nteract-classic with real kernels
==========================================

Everything above is about *building* the app. This section is about
*using* it -- once it's running, nteract-classic is a Jupyter client like
any other: it discovers kernels the standard way, and doesn't need to know
anything special about where a kernel actually runs. This is intentionally
brief; the goal is to get you started, not to replace the real
documentation for each tool, which is linked throughout.

Registering a local kernel, the standard way
------------------------------------------------

If you've used JupyterLab, classic Notebook, or VS Code's Jupyter support
before, you very likely already have kernels registered in the standard
per-user location (``~/Library/Jupyter/kernels`` on macOS,
``~/.local/share/jupyter/kernels`` on Linux), from whichever environment
manager you used to install them -- conda, mamba, pip, pixi, macports,
whatever. nteract-classic discovers these automatically, with **no
project-specific setup at all**: launch it normally (``pixi run
boot-debug``) and they'll be in the Runtime menu.

To register a *new* environment as a kernel, the standard, universal
command is::

    <path-to-python-in-that-env> -m pip install ipykernel   # if not already present
    <path-to-python-in-that-env> -m ipykernel install --user \
        --name my-env --display-name "Python (my-env)"

``--user`` is what makes it a normal, permanent, globally-discoverable
kernel -- visible to nteract-classic and every other Jupyter frontend on
your machine. This is different from, and not a replacement for, this
repo's own ``python-kernel-register`` task (see the task reference below):
that one is a deliberately throwaway, fully-sandboxed kernel that exists
only to verify this build harness works at all, isolated from your real
Jupyter configuration on purpose. For an actual kernel you intend to use,
register it the standard way above.

More detail: `ipykernel's own installation docs
<https://ipykernel.readthedocs.io/en/stable/>`_, and Jupyter's `kernel
specs reference <https://jupyter-client.readthedocs.io/en/stable/kernels.html>`_.

Registering a remote kernel with sshpyk
--------------------------------------------

`sshpyk <https://github.com/casangi/sshpyk>`_ (`PyPI
<https://pypi.org/project/sshpyk/>`_) launches a real Jupyter kernel on a
remote machine over SSH and tunnels the connection back, so it behaves
exactly like a local kernel from any Jupyter frontend's point of view --
including nteract-classic, without any project-specific integration work
at all, since it just registers as a normal kernelspec. This was the
original motivating use case for reviving nteract-classic in the first
place, and is **confirmed working end to end**.

Requirements:

- ``sshpyk`` installed on your local machine
- ``ipykernel`` installed in the target Python environment on the
  **remote** machine
- SSH access to that remote machine, ideally via a ``Host`` entry in
  ``~/.ssh/config`` (sshpyk supports bastion-host setups through a normal
  SSH ``ProxyCommand``, since it just uses your regular SSH configuration)

Install and register::

    pip install sshpyk

    python3 -m sshpyk.kernel.add \
        --host my-remote-host \
        --python /path/to/remote/conda/envs/my-env \
        --display-name "My Remote Kernel"

``--host`` matches a ``Host`` alias from ``~/.ssh/config``, and ``--python``
is the *root* of the remote Python installation (i.e. the executable is
expected at ``<path>/bin/python``), not the interpreter itself. This
writes a standard kernelspec to the normal per-user kernel directory --
exactly like the ``ipykernel install --user`` case above, just with
``argv`` pointing at sshpyk's own SSH-tunneling launcher instead of a
local Python directly.

Confirm it's registered, and see everything else Jupyter can already see::

    python -m sshpyk.kernel.ls -a

At that point it's just another kernel in nteract-classic's Runtime menu.
More detail: the `sshpyk PyPI page <https://pypi.org/project/sshpyk/>`_
(full CLI reference), and its design lineage in `SSH Kernel
<https://github.com/bernhard-42/ssh_ipykernel>`_ and `remote_ikernel
<https://bitbucket.org/tdaff/remote_ikernel>`_ for background on the
underlying approach.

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
  terminal**, once a kernel actually launches -- kernel runtime errors are
  piped to this console with a ``>>>> Logging kernel ... <<<<`` banner.

Main-process log
-----------------

Conversely, anything that happens in Electron's **main** process --
including startup sequencing, the readiness-gate diagnostics below, and
GPU/renderer-crash notices -- only appears in the terminal running
``pixi run boot-debug``, never in the renderer DevTools Console. When in
doubt about which process something belongs to, check both. On Linux,
this is also where you'll see a routine ``libva error:
vaGetDriverNameByIndex()...`` line on machines without GPU hardware-video
drivers -- cosmetic, unrelated to this project, safe to ignore.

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
iterate on than the full pipeline, and already used to independently
confirm this layer on both macOS and Linux.

Gotchas learned the hard way
================================

A handful of sharp edges hit more than once while building this, worth
knowing about before they cost you the same debugging cycle they cost here:

- **``yarn install`` trusts an internal integrity marker, not real file
  state.** If you manually delete something under ``node_modules`` and
  rerun ``yarn install``, it can report ``success Already up-to-date.``
  without noticing anything is missing. Use ``--check-files`` to force a
  real check whenever you've hand-modified ``node_modules``.
- **``npm install <pkg>``, even with ``--no-save``, reconciles the *whole*
  dependency tree against every ``package.json`` in the project** -- not
  just the package you asked for. This silently re-triggered other
  packages' broken native builds twice in this project (``sharp``, and a
  nested ``zeromq@5`` inside ``jmp`` that had been deliberately removed).
  Prefer ``yarn install --ignore-scripts`` for anything meant to be scoped.
- **npm's default resolver is stricter than yarn v1's.** A pre-existing
  peer-dependency conflict in this project's own ``devDependencies``
  (``@typescript-eslint/eslint-plugin`` vs. ``parser``) has always been a
  mere warning under yarn, but hard-fails under npm's ``ERESOLVE``
  algorithm. Any install step here uses yarn for exactly this reason.
- **An idempotent patch script needs a direct path from *any* prior
  state to the desired end state** -- not a chain of upgrades between
  states it happened to pass through during development. See the note in
  `2. @electron/remote migration`_ above.
- **Chromium refuses to fetch sourcemaps over ``file://``.** A
  ``DevTools failed to load source map`` console warning is routine noise
  in this app, not a sign anything failed to load.
- **A pixi ``[feature]`` composes with the base ``[dependencies]`` --
  it does not replace or isolate from them.** Giving a feature's own
  ``python`` version constraint that differs from one already pinned in
  base ``[dependencies]`` produces an unsatisfiable solver conflict, not a
  clear error pointing at the mismatch. If you add a new feature/
  environment, check what the base dependencies already pin first.
- **Prefer RPATH over ``LD_LIBRARY_PATH`` when a launched process's own
  children must not inherit the same library search path.**
  ``LD_LIBRARY_PATH`` is process-wide and inherited by every child
  process -- for an app that spawns Jupyter kernels running against
  completely different, unrelated Python environments, that's a real
  contamination risk, not just a style preference. RPATH baked into the
  specific binary via ``patchelf`` only ever affects that binary's own
  dynamic linking. See `5. Linux support`_ above.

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
     - Read-only recon: confirms the checkout's Electron pins, ``remote`` usage (both the CommonJS ``require()`` form and the ES ``import`` form), and other assumptions this pipeline depends on still hold, before anything is touched.
   * - ``bump-electron-pins``
     - Bumps the three Electron version pins to ``13.6.9``, adds ``@electron/remote`` as a dependency, regenerates the lockfile (fetch-only, ``--ignore-scripts``).
   * - ``patch-remote-context-isolation``
     - Patches ``main/index.ts`` (drops ``allowRendererProcessReuse``, adds ``@electron/remote/main`` init), ``launch.ts`` and ``auth.ts`` (``contextIsolation: false`` + remote ``enable()``).
   * - ``patch-remote-imports``
     - Patches the six ES-import ``remote`` usages, pristine source directly to the final process-type-guarded form in one step (see the gotchas section above for why it's written this way).
   * - ``add-diagnostic-logging``
     - Instruments the splash-readiness-gate observables in ``main/index.ts`` with ``DIAG:`` log lines (see "How to debug it" above).
   * - ``add-zeromq6``
     - Adds ``zeromq@6.6.0`` as a direct dependency, writes ``.npmrc`` (``zmq_shared``, ``macosx_deployment_target``), fetches sources only.
   * - ``patch-jmp``
     - Restores ``jmp`` to a pristine install, then patches its socket internals with the zeromq6 compatibility shim.
   * - ``build-zeromq6``
     - Builds zeromq6 directly (bypassing yarn/npm orchestration, to avoid re-triggering unrelated whole-tree rebuilds), confirms the addon and ``jmp`` both load.
   * - ``install-electron-runtime``
     - Installs the actual Electron 13 runtime binary (separate from header-only rebuild steps -- easy to lose track of, see script comments). On Linux, also patches RPATH into every file under Electron's ``dist/`` directory (``scripts/93-patch-electron-rpath-linux.sh``) -- a no-op on macOS.
   * - ``webpack-build``
     - Builds both bundles (``lib/webpacked-main.js``, ``lib/app.js``) with the OpenSSL legacy-provider workaround.

Launch / debug
------------------

.. list-table::
   :header-rows: 1

   * - Task
     - What it does
   * - ``build``
     - The full pipeline through ``webpack-build``, with **no GUI launch** -- use this while iterating on a fix, to confirm it builds without a window popping up (and possibly crashing) on every run.
   * - ``boot-smoke-test``
     - Launches the app, runs 25s, auto-terminates. Quick pass/fail check, not for active debugging.
   * - ``boot-debug``
     - Launches with remote debugging enabled, no auto-kill, **without** the sandboxed test kernel discoverable. Use this for anything beyond "does it start."
   * - ``boot-debug-python``
     - Same as ``boot-debug``, but with the sandboxed test kernel (see below) discoverable via ``JUPYTER_PATH`` -- lets you test with and without local Python-kernel discovery. Pulls in ``python-kernel-register`` automatically.
   * - ``build-all``
     - The whole pipeline above, through ``boot-smoke-test`` -- i.e. ``build`` plus a launch. Note this means ``build-all`` *does* pop up the GUI; use ``build`` instead if you don't want that yet.

Standalone diagnostics
--------------------------

.. list-table::
   :header-rows: 1

   * - Task
     - What it does
   * - ``debug-shell-env``
     - Tests ``shell-env`` (used by ``prepare-env.ts`` to inherit the user's login-shell ``PATH``) in isolation, with a self-contained timeout.

Local Python kernel testing (sandboxed, optional)
-----------------------------------------------------

Runs in its own pixi environment (``kernel-test``, added on top of the
base toolchain -- the main build environment gains no Python dependency
from this). Registers a fully-isolated, throwaway test kernel purely to
verify local kernel discovery/execution works at all -- **not** a kernel
meant for real use, and never visible outside this project (see
``Using nteract-classic with real kernels`` above for how to register a
real one). Every relevant Jupyter env var (``JUPYTER_PATH``,
``JUPYTER_CONFIG_DIR``, ``JUPYTER_DATA_DIR``, ``JUPYTER_RUNTIME_DIR``,
``IPYTHONDIR``) is redirected into ``.jupyter-sandbox/`` inside this repo;
nothing outside it is ever read or written. Requires ``-e kernel-test`` on
the command line, e.g. ``pixi run -e kernel-test python-kernel-register``.

.. list-table::
   :header-rows: 1

   * - Task
     - What it does
   * - ``python-kernel-register``
     - Registers the sandboxed test kernel via ``ipykernel install --prefix=...`` (never ``--user``), and confirms nothing leaked into ``~/Library/Jupyter/kernels``.
   * - ``python-kernel-verify-discovery``
     - Confirms ``kernelspecs.findAll()`` -- the exact mechanism ``kernel-specs.ts`` uses -- discovers the sandboxed kernel via ``JUPYTER_PATH`` alone, and that both the kernelspec location and the interpreter path are fully sandbox-scoped.
   * - ``python-kernel-clean``
     - Removes the sandbox entirely.

zeromq6 / ``jmp`` regression probe
---------------------------------------

Fully isolated from the real app -- a separate scratch project
(``.scratch-v6/``) that verifies the native-module layer on its own.
Useful for re-checking this specific layer quickly, without running the
full pipeline above. Already used to independently confirm this layer on
both macOS and Linux.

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
in. They were deliberately left as-is during a naming cleanup pass rather
than renumbered, to avoid risking a transcription error in a pipeline that
took a great deal of iteration to get right.

Known limitations / next steps
==================================

- No ``electron-builder`` packaging into a distributable ``.app`` (macOS)
  or Linux package has been attempted yet -- everything so far runs via
  ``electron .`` in dev mode.
- Linux verification covers one specific configuration (a RHEL/Rocky-family
  shared cluster node) -- not exhaustively tested across distros. The
  mechanisms involved (conda-forge GTK/NSS packages, RPATH patching) are
  general, not tied to that specific distro, but that's reasoning, not a
  second confirmed data point.
- See ``CHANGELOG.md``, ``CONTRIBUTING.md``, and ``TROUBLESHOOTING.md``
  for, respectively: a dated record of what's been done, conventions to
  follow when extending this project, and a quick lookup table for
  specific error messages encountered so far.
