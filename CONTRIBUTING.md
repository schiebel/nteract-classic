# Contributing

This is a small, unusual codebase: mostly shell scripts and Python
one-liners that patch a frozen, six-year-old Electron app into working
against a modern toolchain, orchestrated by pixi. `README.rst` covers what
each piece does and why. This document is about *how to safely add to it*
— conventions that were each learned by getting them wrong once.

## The core discipline: verify the smallest thing first

Nearly everything in this repo was built by proving one small, isolated
piece works before wiring it into the real app — never the reverse. The
zeromq6/`jmp` regression probe (`.scratch-v6/`, the `probe-*` tasks)
exists entirely for this reason: it answers "does this native-module
layer work at all" in seconds, completely separate from the ~40-second
full pipeline and the much slower cycle of actually launching the GUI and
reading DevTools output.

**If you're adding something that touches a native module, a new
dependency, or anything platform-specific:** build the smallest possible
standalone reproduction first — a scratch `package.json` with just the
one dependency, a bare Node script, whatever proves the specific thing
you're unsure about. Only once that works should it get wired into the
real pipeline. This is slower up front and dramatically faster overall —
nearly every non-obvious bug in this project's history (the zeromq5
renderer restriction, the vcpkg baseline pin, the RPATH-vs-
`LD_LIBRARY_PATH` question) was found and fixed at the probe layer, not
by debugging the full app.

## Idempotent scripts: pristine to final, directly

Every script under `scripts/` that modifies `nteract-0.28/` must be safe
to run against **any** prior state — most importantly, a genuinely
pristine checkout — not just the state it happened to be developed
against.

The wrong pattern, which broke exactly this way once already
(`scripts/85-patch-remote-imports.sh`, see `README.rst` for the full
story): writing a patch as an *upgrade* from one specific intermediate
state to another, discovered mid-development. When the checkout was later
reset to genuinely pristine, the script recognized neither the pristine
text nor its own expected intermediate state, silently printed `SKIP` for
every file, and the app crashed with the original bug — silently, with no
indication anything was wrong until runtime.

The correct pattern:

```python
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
```

`old` should be the **pristine** source, always — never an intermediate
state from a previous version of the patch. If a patch needs revising
after it's already been applied to your working checkout, prefer
restoring the pristine file first (`rm -rf` the package and reinstall, or
`git checkout` the specific file) over trying to write a script that
detects and upgrades from every possible prior state. Trying to handle
every intermediate state is exactly what broke last time.

A `SKIP` should always be loud and specific — never fail silently, and
never guess. If a script's assumptions about the source no longer hold,
that's a signal something upstream diverged and needs a human to look,
not a case to paper over.

## Prefer yarn over npm for anything touching the whole tree

`npm install <pkg>`, even with `--no-save`, reconciles dependency
resolution against **every** `package.json` in the project — not just
the package you asked for. This has silently re-triggered other
packages' broken native builds twice in this project's history. It has
also hit a hard failure that `yarn` tolerates as a mere warning: a
pre-existing peer-dependency conflict between
`@typescript-eslint/eslint-plugin` and `@typescript-eslint/parser` in
this project's own `devDependencies`, which npm's stricter `ERESOLVE`
resolver refuses to install at all.

Use `yarn install --ignore-scripts` for anything meant to be scoped to
one package's sources. If you need to force a genuinely fresh copy of
something already installed, `rm -rf node_modules/<pkg>` followed by
`yarn install --ignore-engines --ignore-scripts --check-files` — the
`--check-files` flag matters: yarn's default install trusts an internal
integrity marker rather than checking real disk state, and can report
`success Already up-to-date.` after you've manually deleted something it
thinks is still there.

## Platform-specific work: scope it, verify it, don't assume it

When adding something that only applies to one platform:

- Use `[target.<platform>.dependencies]` in `pixi.toml`, never the base
  `[dependencies]` table, so other platforms are genuinely unaffected —
  not just "probably fine."
- Package names on conda-forge cannot be verified without actually
  running `pixi install` — there's no way to check in advance whether a
  guessed name is correct. Expect to iterate; a wrong name fails loudly
  and specifically, and is quick to fix once you see the actual error.
- Before reaching for a process-wide environment variable
  (`LD_LIBRARY_PATH` and similar) to solve a platform-specific runtime
  problem, consider whether anything spawned by the process you're fixing
  needs to *not* inherit it. This project spawns Jupyter kernels against
  arbitrary, unrelated Python environments — a global env var fix for
  Electron's own library loading would leak into every kernel subprocess
  too. RPATH baked into the specific binary (via `patchelf` on Linux)
  solves the same problem without that risk. The general question worth
  asking: does this fix need to be scoped to *this specific binary*, or
  is a broader environment-level fix actually safe here?
- A `[feature.X.dependencies]` table **composes with** the base
  `[dependencies]` table — it does not replace or isolate from it. Check
  what the base table already pins before adding a new, possibly
  conflicting constraint in a feature (a version mismatch here produces
  an unsatisfiable solver error, not a message pointing at the actual
  conflict).

## After any `pixi.toml` change

Run `pixi task list` immediately, before doing anything else. It's cheap,
and it's the fastest way to catch a broken task definition, a duplicate
key, or a task that silently vanished — all of which have happened during
this project's development and were each caught this way.

## When something breaks after a change that "shouldn't have affected it"

Check `pixi.toml`'s task dependency graph before assuming the mechanism
is wrong. Every task always reruns its **entire** upstream dependency
chain from `checkout` onward — pixi has no notion of a task having
"already succeeded" — so a task that looks self-contained may actually be
pulling in and re-executing several other scripts first. More than once
in this project, a "regression" traced back to an earlier script in the
chain silently no-op'ing (an idempotency check quietly skipping something
it shouldn't have) rather than the specific change under investigation.

## Adding a new source patch to `nteract-0.28`

1. Confirm exactly what you're patching against with a read-only recon
   step first (see `scripts/60-inventory.sh` for the pattern) — don't
   assume the source looks like you remember it.
2. Write the patch as pristine-to-final, per above.
3. Test it against a genuinely fresh checkout, not just your current
   working state — `rm -rf nteract-0.28` and rerun `checkout` if you're
   not sure.
4. If the patch touches something that could plausibly break app startup
   (main-process code especially), use `boot-debug` and watch for the
   `DIAG:` readiness-gate lines — see the "Readiness-gate diagnostics"
   section of `README.rst`.
