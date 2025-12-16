#!/bin/bash

# CELERY
sed -i '/^\[CELERY\]/,/^\[/s#^\(redis_broker_ip\s*=\s*\).*#redis_broker_ip = {{ .Values.common.celeryRedis.host }}#' config.ini
sed -i '/^\[CELERY\]/,/^\[/s#^\(redis_broker_port\s*=\s*\).*#redis_broker_port={{ .Values.common.celeryRedis.port }}#' config.ini

# REDIS
sed -i '/^\[REDIS\]/,/^\[/s#^\(HOST\s*=\s*\).*#HOST={{ .Values.common.redis.host }}#' config.ini
sed -i '/^\[REDIS\]/,/^\[/s#^\(PORT\s*=\s*\).*#PORT={{ .Values.common.redis.port }}#' config.ini
sed -i '/^\[REDIS\]/,/^\[/s#^\(is_cluster\s*=\s*\).*#is_cluster={{ .Values.common.redis.is_cluster }}#' config.ini
sed -i '/^\[REDIS\]/,/^\[/s#^\(username\s*=\s*\).*#username={{ .Values.common.redis.username | default "" }}#' config.ini
sed -i '/^\[REDIS\]/,/^\[/s#^\(password\s*=\s*\).*#password={{ .Values.common.redis.password | default "" }}#' config.ini

# FAST
sed -i '/^\[FAST\]/,/^\[/s#^\(HOST\s*=\s*\).*#HOST={{ .Values.servicesEndpoints.tisApi.host }}#' config.ini
sed -i '/^\[FAST\]/,/^\[/s#^\(PORT\s*=\s*\).*#PORT={{ .Values.servicesEndpoints.tisApi.grpcPort }}#' config.ini
sed -i '/^\[FAST\]/,/^\[/s#^\(CITY_NAME\s*=\s*\).*#CITY_NAME=SAND#' config.ini

# FOLDER_PATH
sed -i '/^\[FOLDER_PATH\]/,/^\[/s#^\(root\s*=\s*\).*#root = /uploads/models#' config.ini

# GRPC
sed -i '/^\[GRPC\]/,/^\[/s#^\(host\s*=\s*\).*#host={{ .Values.servicesEndpoints.tisApi.host }}#' config.ini
sed -i '/^\[GRPC\]/,/^\[/s#^\(port\s*=\s*\).*#port={{ .Values.servicesEndpoints.tisApi.grpcPort }}#' config.ini
sed -i '/^\[GRPC\]/,/^\[/s#^\(auth_licence\s*=\s*\).*#auth_licence={{ .Values.common.authLicence }}#' config.ini
sed -i '/^\[GRPC\]/,/^\[/s#^\(auth_client\s*=\s*\).*#auth_client={{ .Values.common.authClient }}#' config.ini

# WEB
sed -i '/^\[WEB\]/,/^\[/s#^\(tis_api_web_host\s*=\s*\).*#tis_api_web_host={{ .Values.servicesEndpoints.tisApi.host }}#' config.ini
sed -i '/^\[WEB\]/,/^\[/s#^\(tis_api_web_port\s*=\s*\).*#tis_api_web_port={{ .Values.servicesEndpoints.tisApi.apiPort }}#' config.ini

# API
sed -i '/^\[API\]/,/^\[/s#^\(host\s*=\s*\).*#host={{ .Values.servicesEndpoints.tisApi.host }}#' config.ini
sed -i '/^\[API\]/,/^\[/s#^\(port\s*=\s*\).*#port={{ .Values.servicesEndpoints.tisApi.apiPort }}#' config.ini
sed -i '/^\[API\]/,/^\[/s#^\(auth_licence\s*=\s*\).*#auth_licence={{ .Values.common.authLicence }}#' config.ini
sed -i '/^\[API\]/,/^\[/s#^\(auth_client\s*=\s*\).*#auth_client={{ .Values.common.authClient }}#' config.ini

#MQTT
sed -i '/^\[MQTT\]/,/^\[/s#^\(host\s*=\s*\).*#host={{ .Values.common.mqtt.host }}#' config.ini
sed -i '/^\[MQTT\]/,/^\[/s#^\(port\s*=\s*\).*#port={{ .Values.common.mqtt.port }}#' config.ini

# MYSQL
sed -i '/^\[MYSQL\]/,/^\[/s#^\(host\s*=\s*\).*#host={{ .Values.common.mysql.host }}#' config.ini
sed -i '/^\[MYSQL\]/,/^\[/s#^\(username\s*=\s*\).*#username = {{ .Values.common.mysql.user }}#' config.ini
sed -i '/^\[MYSQL\]/,/^\[/s#^\(password\s*=\s*\).*#password = {{ .Values.common.mysql.password }}#' config.ini
sed -i '/^\[MYSQL\]/,/^\[/s#^\(port\s*=\s*\).*#port = {{ .Values.common.mysql.port }}#' config.ini
sed -i '/^\[MYSQL\]/,/^\[/s#^\(database\s*=\s*\).*#database = transit#' config.ini
sed -i '/^\[MYSQL\]/,/^\[/s#^\(audit_database\s*=\s*\).*#audit_database = transit_audit#' config.ini
sed -i '/^\[MYSQL\]/,/^\[/s#^\(htms_database\s*=\s*\).*#htms_database = htms#' config.ini
sed -i '/^\[MYSQL\]/,/^\[/s#^\(htms_tvm_database\s*=\s*\).*#htms_tvm_database = htms_tvm#' config.ini

# SERVER_CONF
sed -i '/^\[SERVER_CONF\]/,/^\[/s#^\(web_api_port\s*=\s*\).*#web_api_port = {{ .Values.servicesEndpoints.fastApi.port }}#' config.ini
sed -i '/^\[SERVER_CONF\]/,/^\[/s#^\(view_docs\s*=\s*\).*#view_docs = {{ .Values.services.fastApi.config.serverConf.viewDocs | default 1 }}#' config.ini
sed -i '/^\[SERVER_CONF\]/,/^\[/s#^\(web_api_workers\s*=\s*\).*#web_api_workers = {{ .Values.services.fastApi.config.serverConf.webApiWorkers | default 4 }}#' config.ini


#SQL_file_path
sed -i '/^\[SQL_file_path\]/,/^\[/s#^\(sql_file_path\s*=\s*\).*#web_api_port = /opt/sumo_api.db#' config.ini

#FAFS
sed -i '/^\[FAFS\]/,/^\[/s#^\(SUMO_BIN_DIR\s*=\s*\).*#SUMO_BIN_DIR = /usr/local/bin#' config.ini

#OD_ESTIMATION
sed -i '/^\[OD_ESTIMATION\]/,/^\[/s#^\(od_file_path\s*=\s*\).*#od_file_path = /uploads/models/fast/od/od6.csv#' config.ini
