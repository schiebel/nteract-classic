#!/usr/bin/env bash
set -euo pipefail

: "${PIXI_PROJECT_ROOT:?}"
SANDBOX="${PIXI_PROJECT_ROOT}/.jupyter-sandbox"
KERNEL_NAME="nteract-classic-test-python"

echo "== verifying kernelspecs.findAll() discovers the sandboxed kernel via"
echo "   JUPYTER_PATH alone -- the real mechanism kernel-specs.ts uses =="

mkdir -p "${PIXI_PROJECT_ROOT}/.scratch-kernel-discovery"
cd "${PIXI_PROJECT_ROOT}/.scratch-kernel-discovery"

if [ ! -d node_modules/kernelspecs ]; then
  cat > package.json <<'EOF'
{
  "name": "kernel-discovery-probe",
  "version": "0.0.0",
  "private": true,
  "dependencies": { "kernelspecs": "^2.0.0" }
}
EOF
  yarn install --ignore-engines
fi

export JUPYTER_PATH="${SANDBOX}/prefix/share/jupyter"
export JUPYTER_CONFIG_DIR="${SANDBOX}/config"
export JUPYTER_DATA_DIR="${SANDBOX}/data"
export JUPYTER_RUNTIME_DIR="${SANDBOX}/runtime"
export IPYTHONDIR="${SANDBOX}/ipython"

node -e "
const kernelspecs = require('kernelspecs');
kernelspecs.findAll().then(specs => {
  const found = specs['nteract-classic-test-python'];
  if (!found) {
    console.error('FAIL: kernel not discovered. Found instead:', Object.keys(specs));
    process.exit(1);
  }
  console.log('OK: discovered via JUPYTER_PATH');
  console.log('  display_name:', found.spec.display_name);
  console.log('  kernel.json directory:', found.resources_dir);
  console.log('  argv[0] (python interpreter):', found.spec.argv[0]);

  if (!found.resources_dir.includes('.jupyter-sandbox')) {
    console.error('FAIL: kernelspec registration is not inside .jupyter-sandbox -- isolation broken');
    process.exit(1);
  }
  console.log('OK: kernelspec registration is sandboxed');

  if (!found.spec.argv[0].includes('.pixi/envs/kernel-test')) {
    console.error('FAIL: interpreter is not the pixi-managed kernel-test environment');
    process.exit(1);
  }
  console.log('OK: interpreter is the pixi-managed kernel-test environment, not any external/global python');
});
"



