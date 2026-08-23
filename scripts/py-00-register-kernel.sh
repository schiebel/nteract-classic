#!/usr/bin/env bash
set -euo pipefail

: "${PIXI_PROJECT_ROOT:?this task must be run via 'pixi run -e kernel-test ...'}"

SANDBOX="${PIXI_PROJECT_ROOT}/.jupyter-sandbox"

echo "== registering a fully-sandboxed test Python kernel =="
echo "   Sandbox root: ${SANDBOX}"
echo "   Every Jupyter-related env var is redirected here. Nothing outside"
echo "   this directory is read or written by this step."

mkdir -p "${SANDBOX}"/{prefix,config,data,runtime,ipython}

export JUPYTER_CONFIG_DIR="${SANDBOX}/config"
export JUPYTER_DATA_DIR="${SANDBOX}/data"
export JUPYTER_RUNTIME_DIR="${SANDBOX}/runtime"
export IPYTHONDIR="${SANDBOX}/ipython"

KERNEL_NAME="nteract-classic-test-python"

python -m ipykernel install \
  --prefix="${SANDBOX}/prefix" \
  --name="${KERNEL_NAME}" \
  --display-name="Python 3 (nteract-classic test -- do not use for real work)"

KERNEL_JSON="${SANDBOX}/prefix/share/jupyter/kernels/${KERNEL_NAME}/kernel.json"
test -f "${KERNEL_JSON}" && \
  echo "OK: kernel.json written to ${KERNEL_JSON}" || \
  { echo "FAIL: kernel.json not found where expected"; exit 1; }

echo ""
echo "== confirming nothing leaked into your actual global kernel directory =="
find ~/Library/Jupyter/kernels -iname "*${KERNEL_NAME}*" 2>/dev/null \
  && { echo "UNEXPECTED: found a match above -- something is wrong, investigate"; exit 1; } \
  || echo "OK: confirmed nothing matching this kernel exists under ~/Library/Jupyter/kernels"
