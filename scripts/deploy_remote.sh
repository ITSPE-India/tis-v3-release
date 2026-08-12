#!/bin/bash
set -e

echo "🚀 Production Deploy: ${SITE_NAME} | Method: ${DEPLOY_METHOD}"

# ==========================================
# METHOD 1: FULL OR PARTIAL TARBALL
# ==========================================
if [ "$DEPLOY_METHOD" == "FULL_TARBALL" ]; then
    RELEASE_TAR="${TIS_ROOT}/${TAR_FILENAME}"

    if [ ! -f "${RELEASE_TAR}" ]; then
        echo "❌ ERROR: Release file ${RELEASE_TAR} not found!"
        exit 1
    fi

    echo "📥 Loading images from ${RELEASE_TAR}..."
    # Capture the output so we know exactly what images were loaded
    LOAD_OUTPUT=$(docker load -i "${RELEASE_TAR}")
    echo "$LOAD_OUTPUT"

    # Extract the loaded image names dynamically
    LOADED_IMAGES=$(echo "$LOAD_OUTPUT" | grep "Loaded image" | awk '{print $3}')

    if [ -z "$LOADED_IMAGES" ]; then
        echo "❌ ERROR: No images were found in the tarball!"
        exit 1
    fi

    echo "🔍 Syncing Local Images with Site Registry..."
    for full_image in $LOADED_IMAGES; do
        # Extract base name (e.g., if image is 'ubuntu/tis-api:v3', we just want 'tis-api')
        base_name=$(echo "$full_image" | awk -F'/' '{print $NF}' | cut -d':' -f1)
        
        REGISTRY_IMAGE="${REGISTRY}/${base_name}:latest"
        
        LOCAL_ID=$(docker images -q "${full_image}" | head -n 1)
        REGISTRY_ID=$(docker inspect --format='{{.Id}}' "${REGISTRY_IMAGE}" 2>/dev/null || echo "missing")

        if [ "$LOCAL_ID" == "$REGISTRY_ID" ]; then
            echo "✅ ${base_name} is already up-to-date."
        else
            echo "🔄 Tagging and Pushing ${base_name}..."
            docker tag "${full_image}" "${REGISTRY_IMAGE}"
            docker push "${REGISTRY_IMAGE}"
        fi
    done

# ==========================================
# METHOD 2: PULL SPECIFIC IMAGES
# ==========================================
elif [ "$DEPLOY_METHOD" == "PULL_SPECIFIC_IMAGES" ]; then
    
    echo "🔍 Pulling specific images from Central Registry (${CENTRAL_REGISTRY})..."
    
    for img in $IMAGE_TAGS; do
        echo "⬇️ Fetching ${img}..."
        
        # 1. Pull from the Release Machine's central registry
        docker pull "${CENTRAL_REGISTRY}/${img}"
        
        # 2. Extract base name (e.g., if img is tis-api:v3.8, base_name is tis-api)
        base_name=$(echo "$img" | cut -d':' -f1)
        
        # 3. Format it for the Edge Site's local registry
        LOCAL_REGISTRY_IMAGE="${REGISTRY}/${base_name}:latest"
        
        echo "🔄 Tagging and Pushing to site registry as ${LOCAL_REGISTRY_IMAGE}..."
        docker tag "${CENTRAL_REGISTRY}/${img}" "${LOCAL_REGISTRY_IMAGE}"
        docker push "${LOCAL_REGISTRY_IMAGE}"
    done
fi

# ==========================================
# REDEPLOYMENT LOGIC (Runs for both methods)
# ==========================================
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
    fi

    echo "🔄 Deploying Stack..."
    python3 -u tis-deploy.py
else
    echo "❌ ERROR: Deployment directory ${TIS_ROOT}/tis missing on remote!"
    exit 1
fi
