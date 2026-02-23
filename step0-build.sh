#!/bin/bash
# ─────────────────────────────────────────────────────────────────────────────
# step0-build.sh  –  Build (or rebuild) the cfd-stack Docker image.
#
# Run this once, and again any time you change the Dockerfile.
# Place this script in the same folder as your Dockerfile and salome.tar.gz.
#
# Usage:  ./step0-build.sh
# ─────────────────────────────────────────────────────────────────────────────
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
IMAGE="cfd-stack:latest"

echo "==> Build context: ${SCRIPT_DIR}"

# Sanity checks
if [ ! -f "${SCRIPT_DIR}/Dockerfile" ]; then
    echo "ERROR: Dockerfile not found in ${SCRIPT_DIR}"
    exit 1
fi

if [ ! -f "${SCRIPT_DIR}/salome.tar.gz" ]; then
    echo "ERROR: salome.tar.gz not found in ${SCRIPT_DIR}"
    echo "  Download a Universal Linux or Ubuntu 18.04 Salome 9.x tarball from:"
    echo "  https://www.salome-platform.org/downloads/current-version"
    echo "  Rename it to salome.tar.gz and place it next to this script."
    exit 1
fi

echo "==> Building image: ${IMAGE}  (this will take 20-40 min on first run)"
docker build \
    --platform linux/amd64 \
    -t "${IMAGE}" \
    "${SCRIPT_DIR}"

echo ""
echo "==> Build complete.  Image: ${IMAGE}"
echo "    Next step:  ./step1-salome.sh [case-name]"
