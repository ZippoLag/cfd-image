#!/bin/bash
# ─────────────────────────────────────────────────────────────────────────────
# step2-setup.sh  –  Prepare the coupled OpenFOAM + Elmer case.
#
# Runs non-interactively (no GUI/VNC started). Copies the levitation2D
# template if your case has no system/ yet, then runs setFields, decomposePar,
# and ElmerGrid.
#
# Usage:  ./step2-setup.sh [case-name] [nCores]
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
    echo "  Run step1-salome.sh first, or create the folder manually."
    exit 1
fi

echo "==> Case: ${CASE_NAME}  |  Cores: ${N_CORES}"
echo "==> Running setup inside container (no GUI)..."

docker run --rm \
    --platform linux/amd64 \
    -e HOST_USER_ID="$(id -u)" \
    -e HOST_USER_GID="$(id -g)" \
    -e CFD_NO_GUI=1 \
    -v "${CASE_DIR}:/home/openfoam/EOF-Library/runs/${CASE_NAME}" \
    "${IMAGE}" \
    bash -lc "
set -e

# Source the full CFD environment (OpenFOAM + EOF-Library + Elmer)
source /etc/cfd-env.sh

cd /home/openfoam/EOF-Library/runs/${CASE_NAME}

# ── Seed from levitation2D template if no case files yet ──────────────────
if [ ! -d system ]; then
    echo '>>> No system/ found – copying levitation2D template...'
    cp -rn /opt/EOF-Library/tests/levitation2D/. .
    echo '>>> Template copied. Edit system/decomposeParDict and case.sif'
    echo '    before running the solver if using your own mesh.'
fi

# ── Update core count in decomposeParDict ────────────────────────────────
if [ -f system/decomposeParDict ]; then
    sed -i 's/numberOfSubdomains  *[0-9]*/numberOfSubdomains  ${N_CORES}/' system/decomposeParDict
    echo '>>> decomposeParDict updated to ${N_CORES} cores'
fi

# ── setFields ────────────────────────────────────────────────────────────
echo ''
echo '>>> setFields'
setFields

# ── decomposePar ─────────────────────────────────────────────────────────
echo ''
echo '>>> decomposePar'
decomposePar

# ── ElmerGrid ────────────────────────────────────────────────────────────
if [ -d meshElmer ]; then
    echo ''
    echo '>>> ElmerGrid (partitioning Elmer mesh into ${N_CORES} parts)'
    ElmerGrid 2 2 meshElmer -metis ${N_CORES}
else
    echo ''
    echo 'NOTE: meshElmer/ not found – skipping ElmerGrid.'
    echo '  This is fine for the levitation2D demo (mesh is pre-made).'
    echo '  For your own geometry, export meshElmer/ from Salome first.'
fi

echo ''
echo '>>> Setup complete.'
"

echo ""
echo "==> Done. Check ${CASE_DIR} for processor*/ folders."
echo "    Next step:  ./step3-run.sh ${CASE_NAME} ${N_CORES}"