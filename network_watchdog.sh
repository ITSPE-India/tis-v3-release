#!/bin/bash

# Configuration
TARGET_IPS=("172.16.0.100" "172.16.3.101")  # Array of target IPs
PING_COUNT=3
NETWORK_INTERFACE="eth1"  # Replace with your network interface (e.g., enp0s3, check with `ip a`)

# Log file
LOG_FILE="/var/log/network_check.log"

# Function to log messages
log_message() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1" >> "$LOG_FILE"
}

# Function to restart network adapter
restart_network() {
    log_message "Restarting network adapter $NETWORK_INTERFACE"
    # For Ubuntu 20.04 Desktop, using NetworkManager
    sudo nmcli networking off
    sleep 2
    sudo nmcli networking on
    if [ $? -eq 0 ]; then
        log_message "Network adapter restarted successfully"
    else
        log_message "Failed to restart network adapter"
    fi
}

# Main check
all_pings_failed=true
for TARGET_IP in "${TARGET_IPS[@]}"; do
    # Check ping for each IP
    ping -c "$PING_COUNT" "$TARGET_IP" > /dev/null 2>&1
    if [ $? -eq 0 ]; then
        log_message "Ping to $TARGET_IP successful"
        all_pings_failed=false
    else
        log_message "Ping to $TARGET_IP failed"
    fi
done

# Restart network only if all pings fail
if [ "$all_pings_failed" = true ]; then
    log_message "All pings failed. Restarting network..."
    restart_network
fi
