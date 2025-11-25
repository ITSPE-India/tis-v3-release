<?php
define('DB_USER','{{ .Values.common.mysql.user }}');
define('DB_PASSWORD','{{ .Values.common.mysql.password }}');
define('DB_HOST','{{ .Values.common.mysql.host }}');
define('DB_DBNAME','transit');
define('FILE_UPLOAD_PATH','/var/www/html/');
define('PATH','/var/www/html/neptune');
define('DEPUTATION_VARIABLE','Working Arrangement');
define('NEPTUNE_API','http://{{ .Values.servicesEndpoints.neptuneApi.host }}:{{ .Values.servicesEndpoints.neptuneApi.port }}/v1');
define('ALGORITHM_PT','http://{{ .Values.servicesEndpoints.serviceApi.host }}:{{ .Values.servicesEndpoints.serviceApi.grpcPort }}');
define('STAFF_VARIABLE','PEN');
define('TS_DATASOURCE', 'ETM,MODELLED,CMP,CTTS,TRAVEL SURVEY');
define('BUS_VARIABLE','Vehicle ID');
define('OPT_API','http://{{ .Values.servicesEndpoints.otp.host }}:{{ .Values.servicesEndpoints.otp.port }}/otp/routers/default/index');
define('BLOCK_VARIABLE','Schedule');
define('SCHEDULE_VARIABLE','Time Table');
define('ADHOC', '');
define('JN_NUMBER','True');
define('TISV2_API','http://{{ .Values.servicesEndpoints.tisApi.host }}:{{ .Values.servicesEndpoints.atisApi.apiPort }}/');
define('PLACE_FINDER','http://{{ .Values.servicesEndpoints.pluto.host }}:{{ .Values.servicesEndpoints.pluto.port }}/placefinder');
define('AUTO_COMPLETE','http://{{ .Values.servicesEndpoints.pluto.host }}:{{ .Values.servicesEndpoints.pluto.port }}/autocomplete');
define('PLUTO_API','http://{{ .Values.servicesEndpoints.pluto.host }}:{{ .Values.servicesEndpoints.pluto.port }}');
define('TIS_PLATFORM_API','');
define('ATIS_API','http://{{ .Values.servicesEndpoints.atisApi.host }}:{{ .Values.servicesEndpoints.atisApi.apiPort }}');
define('PA_ANNOUNCEMENT_API','');
define('ROUTE_UPLOAD_API','');
define('FRAME_ATTRIBUTE', 1);
define('OWNER_ID_DASHBOARD',  1);
?>