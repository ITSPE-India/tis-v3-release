#!/bin/bash
set -e

# Variables provided by Jenkins/SSH export
RELEASE_TAR="${TIS_ROOT}/tis-atcs-${RELEASE_VERSION}.tar.gz"

echo "🚀 Production Deploy: ${SITE_NAME} | Release: ${RELEASE_VERSION}"

if [ ! -f "${RELEASE_TAR}" ]; then
    echo "❌ ERROR: Release file ${RELEASE_TAR} not found!"
    exit 1
fi

# 1. We MUST load the tarball first to get the Image IDs of the selected version
echo "📥 Loading images from ${RELEASE_TAR} to verify content..."
docker load -i "${RELEASE_TAR}"

IMAGES="tis-api tis-hhvm services-api tis-apache platform-algo-container"

echo "🔍 Comparing Local Image IDs with Registry..."
for img in $IMAGES; do
    REGISTRY_IMAGE="${REGISTRY}/${img}:latest"

    # Get the ID of the image we just loaded from the tar
    LOCAL_ID=$(docker images -q "${img}:latest" | head -n 1)

    # Get the ID of the image currently in the registry
    # Use --insecure because your registry is on port 5000 (HTTP)
    REGISTRY_ID=$(docker inspect --format='{{.Id}}' "${REGISTRY_IMAGE}" 2>/dev/null || echo "missing")

    if [ "$LOCAL_ID" == "$REGISTRY_ID" ]; then
        echo "✅ $img is already up-to-date in Registry. Skipping push."
    else
        echo "🔄 $img is different or missing in Registry. Tagging and Pushing..."
        docker tag "${img}:latest" "${REGISTRY_IMAGE}"
        docker push "${REGISTRY_IMAGE}"
    fi
done

# Ensure this directory exists on the remote server
if [ -d "${TIS_ROOT}/tis" ]; then
    cd "${TIS_ROOT}/tis"

    echo "🛑 Removing existing Docker Stack: tis..."
    if docker stack ls | grep -q "tis"; then
        docker stack rm tis

        echo "⏳ Waiting for stack 'tis' to shutdown completely..."
        while [ $(docker stack ps tis -q 2>/dev/null | wc -l) -gt 0 ]; do
            echo -n "."
            sleep 2
        done
        echo -e "\n✅ Stack 'tis' is down."
    else
        echo "ℹ️ Stack 'tis' not running. Skipping removal."
    fi

    echo "🔄 Handing over to Python for Stack Deployment..."
    python3 -u tis-deploy.py
else
    echo "❌ ERROR: Deployment directory ${TIS_ROOT}/tis missing on remote!"
    exit 1
fi
