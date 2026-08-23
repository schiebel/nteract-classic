#!/usr/bin/env bash
set -euo pipefail
: "${REPO_DIR:?}"
: "${PIXI_PROJECT_ROOT:?}"

SANDBOX="${PIXI_PROJECT_ROOT}/.jupyter-sandbox"

if [ ! -d "${SANDBOX}/prefix/share/jupyter/kernels" ]; then
  echo "FAIL: ${SANDBOX} not found -- python-kernel-register should have run as a dependency of this task"
  exit 1
fi

echo "== booting with remote debugging AND the sandboxed Python kernel"
echo "   discoverable (via JUPYTER_PATH) =="
echo "   Everything else identical to plain boot-debug. Look for"
echo "   'Python 3 (nteract-classic test -- do not use for real work)' in"
echo "   the Runtime menu once the window appears."
echo ""
echo "   No auto-kill -- Ctrl+C here when you're done."
echo ""

export JUPYTER_PATH="${SANDBOX}/prefix/share/jupyter"
export JUPYTER_CONFIG_DIR="${SANDBOX}/config"
export JUPYTER_DATA_DIR="${SANDBOX}/data"
export JUPYTER_RUNTIME_DIR="${SANDBOX}/runtime"
export IPYTHONDIR="${SANDBOX}/ipython"

cd "${REPO_DIR}/applications/desktop"
NODE_ENV=development ./node_modules/.bin/electron . --remote-debugging-port=9222
