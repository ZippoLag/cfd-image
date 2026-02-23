#!/bin/bash
# ─────────────────────────────────────────────────────────────────────────────
# step4-paraview.sh  –  Reconstruct parallel results and open ParaView.
#
# Same three connection options as step1-salome.sh.
# Usage:  ./step4-paraview.sh [case-name]
# ─────────────────────────────────────────────────────────────────────────────
set -e

IMAGE="cfd-stack:latest"
CASE_NAME="${1:-myCase}"
RUNS_DIR="${PWD}/runs"
CASE_DIR="${RUNS_DIR}/${CASE_NAME}"

if [ ! -d "${CASE_DIR}" ]; then
    echo "ERROR: Case directory not found: ${CASE_DIR}"
    exit 1
fi

echo "==> Launching ParaView with remote desktop on all ports..."
echo ""
echo "    ① BROWSER: http://localhost:6080/vnc.html"
echo "    ② VNC:     vnc://localhost:5901  (no password)"
echo "    ③ RDP:     localhost:3390  user:openfoam  pass:openfoam"
echo ""
echo "    ParaView will auto-launch in the desktop."
echo "    File → Open → ${CASE_NAME}.foam → Apply"
echo ""

docker run --rm -it \
    --platform linux/amd64 \
    -e HOST_USER_ID="$(id -u)" \
    -e HOST_USER_GID="$(id -g)" \
    -e VNC_GEOMETRY="1470x760" \
    -p 5901:5901 \
    -p 6080:6080 \
    -p 3390:3390 \
    -v "${CASE_DIR}:/home/openfoam/EOF-Library/runs/${CASE_NAME}" \
    "${IMAGE}" \
    bash -lc "
set -e
cd /home/openfoam/EOF-Library/runs/${CASE_NAME}

if [ -d processor0 ]; then
    echo '>>> reconstructPar'
    reconstructPar
else
    echo '>>> Skipping reconstructPar (no processor0/ found)'
fi

touch ${CASE_NAME}.foam
echo '>>> Launching ParaView...'
DISPLAY=:1 LIBGL_ALWAYS_SOFTWARE=1 paraview &

echo '>>> ParaView launched. Connect via browser or VNC to use it.'
# Keep container alive
tail -f /dev/null
"

echo ""
echo "==> Container stopped."