#!/bin/bash
set -euo pipefail
trap 'echo -e "\033[0;31m[ERROR]\033[0m Setup failed at line $LINENO. Check log at /var/log/server_setup.log"; exit 1' ERR

# ===========================================================
# Full Unified Server Setup Script with Resume Support
# ===========================================================
# Usage:
#   ./deploy.sh           # run all phases
#   ./deploy.sh 1         # run Phase 1 only
#   ./deploy.sh 2         # run Phase 2 only
#   ./deploy.sh 3         # run Phase 3 only
# ===========================================================

PHASE="${1:-all}"  # all / 1 / 2 / 3

# =========================
# Configurable variables
# =========================

# --- Server & Git ---
LOCAL_SETUP_PARENT="/home/itspe"
REMOTE_IP="103.110.127.42"
REMOTE_USER="root"
REMOTE_SETUP_PATH="/home/ubuntu/server_setup"
REMOTE_IMAGE_PATH="/home/ubuntu/tis/releases/v3/v3.80.0.0/tis-atcs-v3.80.0.0.tar.gz"
REPO_URL="https://github.com/ITSPE-India/tis-v3.git"

SERVER_SETUP_DIR="$LOCAL_SETUP_PARENT/server_setup"
DB_PATH="$LOCAL_SETUP_PARENT/tis-v3/db/mysql"

OLD_IP="10.10.60.2"
NEW_IP="192.168.3.218"
YAML_FILES=(
  "$LOCAL_SETUP_PARENT/tis/tis.yml"
  "$LOCAL_SETUP_PARENT/tis/tis_services.yml"
)

# --- Docker ---
REGISTRY_CONTAINER="registry"
REGISTRY_IP="$NEW_IP"
DOCKER_DAEMON_FILE="/etc/docker/daemon.json"
DOCKER_NETWORK="netv3"

# --- MySQL ---
MYSQL_USER="root"
MYSQL_PASS="itspe"
MODULE_NAME="ATCS"
databases=(htms tis htms_audit htms_archive htms_backup policing)
declare -A db_files=(
  [tis]="tis.sql"
  [htms_audit]="htms_audit.sql"
  [htms_archive]="htms_archive.sql"
  [htms_backup]="htms_backup.sql"
  [policing]="policing.sql"
)
MYSQL_CMD="mysql --defaults-extra-file=<(echo -e '[client]\nuser=$MYSQL_USER\npassword=$MYSQL_PASS')"

# --- Logging & colors ---
LOG_FILE="/var/log/server_setup.log"
exec > >(tee -a "$LOG_FILE") 2>&1

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

log()     { echo -e "${BLUE}[INFO]${NC} $1"; }
success() { echo -e "${GREEN}[SUCCESS]${NC} $1"; }
warn()    { echo -e "${YELLOW}[SKIPPED]${NC} $1"; }
error()   { echo -e "${RED}[ERROR]${NC} $1"; }

run_cmd() {
    echo -e "${BLUE}[RUNNING]${NC} $1"
    eval "$1"
    local status=$?
    if [ $status -ne 0 ]; then
        echo -e "${RED}[ERROR]${NC} Command failed: $1"
        exit $status
    fi
}

run_scp() {
    echo -e "${BLUE}[RUNNING]${NC} $1"
    exec 3>&1 4>&2
    exec > /dev/tty 2>&1
    bash -c "$1"
    local status=$?
    exec 1>&3 2>&4
    if [ $status -ne 0 ]; then
        echo -e "${RED}[ERROR]${NC} SCP failed: $1"
        exit $status
    fi
}

echo
log "===== Starting Full Server Setup ====="
log "Resume phase: $PHASE"
echo

# ===========================================================
# Phase 1: Install essentials + Docker + Registry + Swarm
# ===========================================================
if [[ "$PHASE" == "all" || "$PHASE" == "1" ]]; then
    log "Phase 1: Installing essential packages and Docker setup"

    ESSENTIALS=(pv git net-tools iputils-ping)
    for pkg in "${ESSENTIALS[@]}"; do
        if dpkg -l | grep -qw "$pkg"; then
            warn "$pkg already installed"
        else
            sudo apt update
            sudo apt install -y "$pkg"
            success "$pkg installed successfully"
        fi
    done
    echo

    if command -v docker >/dev/null 2>&1; then
        warn "Docker already installed"
    else
        cd /tmp
        curl -fsSL https://get.docker.com -o get-docker.sh
        chmod u+x get-docker.sh
        sudo sh get-docker.sh
        success "Docker installed successfully"
    fi

    sudo systemctl enable docker
    sudo systemctl start docker
    echo

    # Docker Registry
    if sudo docker ps -a --format '{{.Names}}' | grep -qw "$REGISTRY_CONTAINER"; then
        if ! sudo docker ps --format '{{.Names}}' | grep -qw "$REGISTRY_CONTAINER"; then
            sudo docker start "$REGISTRY_CONTAINER"
        fi
        warn "Docker registry container already exists"
    else
        sudo docker pull registry:2
        sudo docker run -d -p 5000:5000 --restart=always --name "$REGISTRY_CONTAINER" registry:2
        success "Docker registry container created"
    fi
    echo

    # Configure Docker daemon
    if [ -f "$DOCKER_DAEMON_FILE" ] && grep -q "$REGISTRY_IP:5000" "$DOCKER_DAEMON_FILE"; then
        warn "Docker daemon already configured for $REGISTRY_IP"
    else
        sudo mkdir -p /etc/docker
        cat <<EOF | sudo tee "$DOCKER_DAEMON_FILE"
{
  "insecure-registries": ["$REGISTRY_IP:5000"]
}
EOF
        sudo systemctl restart docker
        success "Docker daemon configured for $REGISTRY_IP"
    fi
    echo

    # Swarm init & network
    if sudo docker info | grep -q "Swarm: active"; then
        warn "Docker Swarm already initialized"
    else
        sudo docker swarm init
        success "Docker Swarm initialized"
    fi

    if sudo docker network ls --format '{{.Name}}' | grep -qw "$DOCKER_NETWORK"; then
        warn "Network '$DOCKER_NETWORK' already exists"
    else
        sudo docker network create -d overlay --attachable "$DOCKER_NETWORK"
        success "Docker network '$DOCKER_NETWORK' created"
    fi
    echo
fi

# ===========================================================
# Phase 2: Git repo + setup folder + TIS + Docker image
# ===========================================================
if [[ "$PHASE" == "all" || "$PHASE" == "2" ]]; then
    log "Phase 2: Git repository, setup folder, TIS folder, Docker image"

    cd "$LOCAL_SETUP_PARENT" || { error "Cannot enter $LOCAL_SETUP_PARENT"; exit 1; }
    REPO_NAME=$(basename "$REPO_URL" .git)

    if [ -d "$LOCAL_SETUP_PARENT/$REPO_NAME/.git" ]; then
        warn "Repository '$REPO_NAME' already exists, skipping clone."
    else
        if [ -z "${GITHUB_TOKEN:-}" ]; then
            read -p "Enter your GitHub Personal Access Token (ghp_...): " GITHUB_TOKEN
        fi
        AUTH_REPO_URL=$(echo "$REPO_URL" | sed "s#https://#https://$GITHUB_TOKEN@#")

        log "Cloning repository with progress..."
        git clone --progress "$AUTH_REPO_URL" "$LOCAL_SETUP_PARENT/$REPO_NAME"
        success "Git repository cloned successfully"
    fi
    echo

    if [ -d "$SERVER_SETUP_DIR" ]; then
        warn "Setup folder already exists, skipping copy."
    else
        log "Copying setup folder from $REMOTE_USER@$REMOTE_IP..."
        run_scp "scp -r ${REMOTE_USER}@${REMOTE_IP}:${REMOTE_SETUP_PATH} \"$LOCAL_SETUP_PARENT\""
        success "Setup folder copied successfully"
    fi
    echo

    # TIS folder copy
    if [ -d "$LOCAL_SETUP_PARENT/tis" ]; then
        warn "TIS folder already exists, skipping copy"
    elif [ -d "$SERVER_SETUP_DIR/tis" ]; then
        run_cmd "sudo cp -r \"$SERVER_SETUP_DIR/tis\" \"$LOCAL_SETUP_PARENT/\""
        success "TIS folder copied successfully"
    else
        warn "TIS folder not found, skipping copy"
    fi
    echo

# Docker image load with progress
IMAGE_FILE=$(basename "$REMOTE_IMAGE_PATH")
IMAGE_NAME=$(basename "$IMAGE_FILE" .tar.gz)
FULL_PATH="$LOCAL_SETUP_PARENT/$IMAGE_FILE"

if sudo docker images | grep -q "$IMAGE_NAME"; then
    warn "Docker image '$IMAGE_NAME' already loaded, skipping."
else
    # Download from remote if not exists
    if [ ! -f "$FULL_PATH" ]; then
        log "Downloading Docker image from remote with progress..."
        ssh "${REMOTE_USER}@${REMOTE_IP}" "cat $REMOTE_IMAGE_PATH" | pv -s $(ssh "${REMOTE_USER}@${REMOTE_IP}" "stat -c%s $REMOTE_IMAGE_PATH") > "$FULL_PATH"
        success "Docker image downloaded successfully"
    fi

    log "Loading Docker image from $FULL_PATH ..."
    if file "$FULL_PATH" | grep -q 'gzip compressed'; then
        if command -v pv >/dev/null 2>&1; then
            pv "$FULL_PATH" | gunzip -c | sudo docker load
        else
            gunzip -c "$FULL_PATH" | sudo docker load
        fi
    else
        if command -v pv >/dev/null 2>&1; then
            pv "$FULL_PATH" | sudo docker load
        else
            sudo docker load -i "$FULL_PATH"
        fi
    fi
    success "Docker image loaded successfully"
fi
    echo

    # Move scripts
    sh_files=("$SERVER_SETUP_DIR"/*.sh)
    if [ -e "${sh_files[0]}" ]; then
        for f in "${sh_files[@]}"; do
            TARGET="$LOCAL_SETUP_PARENT/$(basename "$f")"
            [ -f "$f" ] && [ ! -f "$TARGET" ] && run_cmd "sudo mv \"$f\" \"$TARGET\""
        done
        success "All setup scripts moved successfully"
    else
        warn "No .sh files found or already moved."
    fi
    echo

    # Crontab install
    CRONTAB_FILE="$SERVER_SETUP_DIR/crontab.txt"
    if [ -f "$CRONTAB_FILE" ]; then
        if crontab -l 2>/dev/null | grep -Fq "$(cat "$CRONTAB_FILE")"; then
            warn "Crontab already installed"
        else
            run_cmd "crontab \"$CRONTAB_FILE\""
            success "Crontab installed successfully"
        fi
    else
        warn "crontab.txt not found, skipping."
    fi
    echo
fi

# ===========================================================
# Phase 3: MySQL setup + SQL imports + Docker stack
# ===========================================================
if [[ "$PHASE" == "all" || "$PHASE" == "3" ]]; then
    log "Phase 3: MySQL DB creation, imports, grants, Docker stack deploy"

    # MySQL config
    MYSQL_CNF_SRC="$SERVER_SETUP_DIR/mysqld.cnf"
    MYSQL_CNF_DEST="/etc/mysql/mysql.conf.d/mysqld.cnf"

    if [ -f "$MYSQL_CNF_SRC" ]; then
        if [ -f "$MYSQL_CNF_DEST" ] && cmp -s "$MYSQL_CNF_SRC" "$MYSQL_CNF_DEST"; then
            warn "MySQL config already up-to-date, skipping."
        else
            run_cmd "sudo cp \"$MYSQL_CNF_SRC\" \"$MYSQL_CNF_DEST\""
            sudo systemctl restart mysql
            success "MySQL configuration updated and restarted"
        fi
    else
        warn "mysqld.cnf not found, skipping."
    fi
    echo

    # Database creation
    echo "Creating databases if not exist..."
    for db in "${databases[@]}"; do
      eval "$MYSQL_CMD -e \"CREATE DATABASE IF NOT EXISTS ${db};\""
    done
    success "Database creation done"
    echo

    # Import SQL files
    cd "$DB_PATH" || { echo "Directory not found: $DB_PATH"; exit 1; }

    import_sql() {
      local db_name=$1
      local sql_file=$2
      if [ -f "$sql_file" ]; then
        echo "Importing $sql_file into $db_name..."
        if ! pv "$sql_file" | eval "$MYSQL_CMD $db_name"; then
          echo "ERROR: Failed to import $sql_file into $db_name"
          exit 1
        fi
      else
        echo "File $sql_file not found, skipping..."
      fi
    }

    for file in htms.sql init.sql meta_data.sql world.sql; do
      import_sql htms "$file"
    done

    for db in "${!db_files[@]}"; do
      import_sql "$db" "${db_files[$db]}"
    done
    success "All SQL imports completed"
    echo

    # Update IPs in YAMLs
    for YAML_FILE in "${YAML_FILES[@]}"; do
        if [ ! -f "$YAML_FILE" ]; then
            error "YAML file '$YAML_FILE' not found, exiting."
            exit 1
        fi

        if grep -q "$OLD_IP" "$YAML_FILE"; then
            run_cmd "cp \"$YAML_FILE\" \"$YAML_FILE.bak\""
            run_cmd "sed -i 's/$OLD_IP/$NEW_IP/g' \"$YAML_FILE\""
            success "Replaced $OLD_IP with $NEW_IP in $(basename "$YAML_FILE")"
        else
            warn "IP $OLD_IP not found in $(basename "$YAML_FILE"), skipping replacement."
        fi
    done

    # Push Docker images
    IMAGES=(tis-apache tis-hhvm tis-api platform-algo-container services-api)
    for IMAGE in "${IMAGES[@]}"; do
        if sudo docker images | grep -q "$NEW_IP:5000/$IMAGE"; then
            warn "Image $NEW_IP:5000/$IMAGE:latest already exists"
        else
            run_cmd "sudo docker tag \"$IMAGE:latest\" \"$NEW_IP:5000/$IMAGE:latest\""
            sudo docker push "$NEW_IP:5000/$IMAGE:latest"
            success "Image $IMAGE pushed successfully to $NEW_IP registry"
        fi
    done
    echo

    # Apply grants & update config
    eval "$MYSQL_CMD -e \"
GRANT ALL ON *.* TO 'root'@'%' IDENTIFIED BY '$MYSQL_PASS';
FLUSH PRIVILEGES;
\"" && success "Grants applied"

    eval "$MYSQL_CMD -D htms -e \"
UPDATE tis_config SET modules='${MODULE_NAME}';
\"" && success "htms.tis_config updated successfully"
    echo

    # Deploy Docker stacks
    sudo docker stack deploy -c "$LOCAL_SETUP_PARENT/tis/tis_services.yml" tis_services

    retries=30
    sleep_time=10
    for ((i=1;i<=retries;i++)); do
      not_ready=$(sudo docker service ls --filter "name=tis_services" --format '{{.Replicas}}' | grep -vE '^([0-9]+)/\1$' || true)
      if [ -z "$not_ready" ]; then
        success "All tis_services are running"
        break
      else
        echo "Waiting... ($i/$retries)"
        sleep "$sleep_time"
      fi
    done

    if sudo docker service ls --filter "name=tis_services" --format '{{.Replicas}}' | grep -qE '^([0-9]+)/\1$'; then
      sudo docker stack deploy -c "$LOCAL_SETUP_PARENT/tis/tis.yml" tis
      success "Docker stacks deployed successfully"
    else
      error "tis_services not fully running, exiting without deploying tis"
      exit 1
    fi
    echo
fi

success "🎯 Full server setup completed successfully!"
log "Logs saved at: $LOG_FILE"
