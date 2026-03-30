#!/bin/bash

STACK_NAME="tis"
COMPOSE_FILE="/home/dmshpl/tis/tis.yml"
STACK_SERVICES_NAME="tis_services"
COMPOSE_SERVICES_FILE="/home/dmshpl/tis/tis_services.yml"

shutdown_containers=$(docker stack ps $STACK_NAME | awk '$5 == "Shutdown" {print}')
shutdown_services_containers=$(docker stack ps $STACK_SERVICES_NAME | awk '$5 == "Shutdown" {print}')

if [ -n "$shutdown_containers" ] || [ -n "$shutdown_services_containers" ]; then
    echo "$(date '+%Y-%m-%d %H:%M:%S') - Shutdown containers found in one or both stacks. Removing stacks '$STACK_NAME' and '$STACK_SERVICES_NAME' and redeploying." >> /var/log/cronjob.txt

    docker stack rm $STACK_NAME
    docker stack rm $STACK_SERVICES_NAME

    echo "Waiting for containers to be removed..."
    sleep 20
    docker stack deploy -c $COMPOSE_SERVICES_FILE $STACK_SERVICES_NAME
    echo "waiting for tis_services are starting"
    sleep 20
    docker stack deploy -c $COMPOSE_FILE $STACK_NAME
    sleep 10
    echo "$(date '+%Y-%m-%d %H:%M:%S') - Stacks '$STACK_NAME' and '$STACK_SERVICES_NAME' redeployed." >> /var/log/cronjob.txt
else
    echo "$(date '+%Y-%m-%d %H:%M:%S') - No shutdown containers found. No action taken." >> /var/log/cronjob.txt
fi
