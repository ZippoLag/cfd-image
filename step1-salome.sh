#!/bin/bash
# ─────────────────────────────────────────────────────────────────────────────
# step1-salome.sh  –  Launch Salome with full remote desktop access.
#
# Three ways to connect once container starts:
#   BROWSER : http://localhost:6080/vnc.html  (no client needed!)
#   VNC     : vnc://localhost:5901            (macOS Screen Sharing / RealVNC)
#   RDP     : localhost:3390                  (Microsoft Remote Desktop app)
#               user: openfoam  password: openfoam
#
# Usage:  ./step1-salome.sh [case-name]
#   case-name defaults to "myCase"
# ─────────────────────────────────────────────────────────────────────────────
set -e

IMAGE="cfd-stack:latest"
CASE_NAME="${1:-myCase}"
RUNS_DIR="${PWD}/runs"
CASE_DIR="${RUNS_DIR}/${CASE_NAME}"

mkdir -p "${CASE_DIR}"

echo "==> Case directory: ${CASE_DIR}"
echo "==> Starting container..."
echo ""
echo "    Wait for the banner, then connect using ANY of:"
echo ""
echo "    ① BROWSER (easiest — open in Safari or Chrome):"
echo "       http://localhost:6080/vnc.html"
echo ""
echo "    ② VNC — macOS Finder → Go → Connect to Server (⌘K):"
echo "       vnc://localhost:5901   (no password)"
echo ""
echo "    ③ RDP — Microsoft Remote Desktop app → Add PC:"
echo "       PC name: localhost:3390"
echo "       Username: openfoam   Password: openfoam"
echo ""
echo "    Inside the desktop, open a terminal and run:  salome"
echo ""
echo "    Your case folder: /home/openfoam/EOF-Library/runs/${CASE_NAME}"
echo "    Press Ctrl-C to stop."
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
    bash -l

echo ""
echo "==> Container stopped."
echo "    Check ${CASE_DIR} for exported mesh files."
echo "    Next step: ./step2-setup.sh ${CASE_NAME}"