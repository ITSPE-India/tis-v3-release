#!/bin/bash
# CELERY
sed -i '/^\[CELERY\]/,/^\[/s#^\(redis_broker_ip\s*=\s*\).*#redis_broker_ip = {{ .Values.common.celeryRedis.host }}#' config.ini
sed -i '/^\[CELERY\]/,/^\[/s#^\(redis_broker_port\s*=\s*\).*#redis_broker_port={{ .Values.common.celeryRedis.port }}#' config.ini

#GRPC
sed -i '/^\[GRPC\]/,/^\[/s|^\(HOST\s*=\s*\).*|HOST=tis_api|' config.ini
sed -i '/^\[GRPC\]/,/^\[/s|^\(PORT\s*=\s*\).*|PORT=50051|' config.ini


# GRPC
sed -i '/^\[GRPC\]/,/^\[/s#^\(HOST\s*=\s*\).*#HOST={{ .Values.servicesEndpoints.tisApi.grpcHost }}#' config.ini
sed -i '/^\[GRPC\]/,/^\[/s#^\(PORT\s*=\s*\).*#PORT={{ .Values.servicesEndpoints.tisApi.grpcPort }}#' config.ini
sed -i '/^\[GRPC\]/,/^\[/s#^\(auth_licence\s*=\s*\).*#auth_licence={{ .Values.common.authLicence }}#' config.ini
sed -i '/^\[GRPC\]/,/^\[/s#^\(auth_client\s*=\s*\).*#auth_client={{ .Values.common.authClient }}#' config.ini


#MEMCACHE
sed -i '/^\[MEMCACHE\]/,/^\[/s#^\(HOST\s*=\s*\).*#HOST={{ .Values.common.memcache.host }}#' config.ini
sed -i '/^\[MEMCACHE\]/,/^\[/s#^\(PORT\s*=\s*\).*#PORT={{ .Values.common.memcache.port }}#' config.ini

#MQTT
sed -i '/^\[MQTT\]/,/^\[/s#^\(host\s*=\s*\).*#host={{ .Values.common.mqtt.host }}#' config.ini
sed -i '/^\[MQTT\]/,/^\[/s#^\(port\s*=\s*\).*#port={{ .Values.common.mqtt.port }}#' config.ini
