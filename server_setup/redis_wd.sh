#!/bin/bash
SERVICE_NAME="tis_services_redis" LOG_FILE="/var/log/redis_wd.log" check_and_restart() {
    if [ -f /tmp/redis_restart.lock ]; then
        echo "$(date '+%Y-%m-%d %H:%M:%S') - Restart already in progress, skipping." >> "$LOG_FILE"
        return
    fi
    touch /tmp/redis_restart.lock
    # Get current state of the Redis service task
    STATUS=$(docker service ps $SERVICE_NAME --no-trunc --format '{{.CurrentState}}' 2>/dev/null | head -n 1)
    TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S')
    if [ -z "$STATUS" ]; then
        echo "$TIMESTAMP - Error: Unable to retrieve service status." >> "$LOG_FILE"
    elif [[ "$STATUS" != Running* ]]; then
        echo "$TIMESTAMP - Redis service is DOWN (Status: $STATUS). Restarting..." | tee -a "$LOG_FILE"
        docker service update --force "$SERVICE_NAME" >> "$LOG_FILE" 2>&1
    else
        echo "$TIMESTAMP - Redis service is running fine (Status: $STATUS)." >> "$LOG_FILE"
    fi
    rm -f /tmp/redis_restart.lock
}
check_and_restart
