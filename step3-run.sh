#!/bin/bash
# ─────────────────────────────────────────────────────────────────────────────
# step3-run.sh  –  Run the coupled mhdInterFoam6 + ElmerSolver_mpi simulation.
#
# Runs non-interactively (no GUI). Live solver output printed to terminal.
# Ctrl-C to interrupt.
#
# Usage:  ./step3-run.sh [case-name] [nCores]
#   case-name  defaults to "myCase"
#   nCores     defaults to 2
# ─────────────────────────────────────────────────────────────────────────────
set -e

IMAGE="cfd-stack:latest"
CASE_NAME="${1:-myCase}"
N_CORES="${2:-2}"
RUNS_DIR="${PWD}/runs"
CASE_DIR="${RUNS_DIR}/${CASE_NAME}"

if [ ! -d "${CASE_DIR}" ]; then
    echo "ERROR: Case directory not found: ${CASE_DIR}"
    exit 1
fi

if [ ! -d "${CASE_DIR}/processor0" ]; then
    echo "ERROR: processor0/ not found in ${CASE_DIR}"
    echo "  Run step2-setup.sh first."
    exit 1
fi

echo "==> Launching solver: mhdInterFoam6 + ElmerSolver_mpi"
echo "    Case: ${CASE_NAME}  |  Cores: ${N_CORES}"
echo "    Live output below – Ctrl-C to interrupt."
echo ""

docker run --rm -it \
    --platform linux/amd64 \
    -e HOST_USER_ID="$(id -u)" \
    -e HOST_USER_GID="$(id -g)" \
    -e CFD_NO_GUI=1 \
    -v "${CASE_DIR}:/home/openfoam/EOF-Library/runs/${CASE_NAME}" \
    "${IMAGE}" \
    bash -lc "
set -e

# Source the full CFD environment
source /etc/cfd-env.sh

cd /home/openfoam/EOF-Library/runs/${CASE_NAME}

# Verify solver is on PATH
SOLVER=\$(which mhdInterFoam6 2>/dev/null || true)
if [ -z \"\${SOLVER}\" ]; then
    echo 'ERROR: mhdInterFoam6 not found after sourcing environment.'
    echo 'Check that step0-build.sh completed successfully.'
    exit 1
fi
echo '>>> Solver: '\${SOLVER}
echo ''

# Run coupled simulation
# -x passes sourced env vars into MPI worker processes
mpirun \
    -n ${N_CORES} \
    -x PATH \
    -x LD_LIBRARY_PATH \
    -x WM_PROJECT_DIR \
    -x FOAM_LIBBIN \
    -x FOAM_APPBIN \
    -x FOAM_MPI \
    mhdInterFoam6 -parallel \
    : \
    -n ${N_CORES} \
    ElmerSolver_mpi case.sif
"

echo ""
echo "==> Solver finished. Results are in ${CASE_DIR}"
echo "    Next step:  ./step4-paraview.sh ${CASE_NAME}"