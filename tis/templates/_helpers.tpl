{{/*
Gateway API helpers (Envoy Gateway). See the "gateway" block in values.yaml.
*/}}

{{/*
EnvoyProxy: the Envoy deployment/Service generated for one Gateway.
Call with: dict "name" <EnvoyProxy name> "gatewayName" <Gateway name> "cfg" <gateway.web | gateway.device>
*/}}
{{- define "tis.gateway.envoyProxy" -}}
{{- $cfg := .cfg -}}
{{- $hpa := dig "autoscaling" "enabled" false $cfg -}}
apiVersion: gateway.envoyproxy.io/v1alpha1
kind: EnvoyProxy
metadata:
  name: {{ .name }}
spec:
  provider:
    type: Kubernetes
    kubernetes:
      envoyDeployment:
        {{- if not $hpa }}
        replicas: {{ $cfg.replicas }}
        {{- end }}
        container:
          resources:
            {{- toYaml $cfg.resources | nindent 12 }}
        pod:
          annotations:
            # scraped by the existing Prometheus "kubernetes-pods" job
            prometheus.io/scrape: "true"
            prometheus.io/port: "19001"
            prometheus.io/path: /stats/prometheus
          topologySpreadConstraints:
            # zone = Proxmox host (labelled by envoy-gateway.yml), so one host can fail
            - maxSkew: 1
              topologyKey: topology.kubernetes.io/zone
              whenUnsatisfiable: ScheduleAnyway
              labelSelector:
                matchLabels:
                  gateway.envoyproxy.io/owning-gateway-name: {{ .gatewayName }}
            - maxSkew: 1
              topologyKey: kubernetes.io/hostname
              whenUnsatisfiable: ScheduleAnyway
              labelSelector:
                matchLabels:
                  gateway.envoyproxy.io/owning-gateway-name: {{ .gatewayName }}
      {{- if $hpa }}
      envoyHpa:
        minReplicas: {{ $cfg.autoscaling.minReplicas }}
        maxReplicas: {{ $cfg.autoscaling.maxReplicas }}
        metrics:
          - type: Resource
            resource:
              name: cpu
              target:
                type: Utilization
                averageUtilization: {{ $cfg.autoscaling.cpuUtilization }}
      {{- end }}
      envoyPDB:
        minAvailable: 1
      envoyService:
        type: LoadBalancer
        # keep the real client IP (needed for the device CIDR allowlist and access logs)
        externalTrafficPolicy: Local
        annotations:
          metallb.universe.tf/loadBalancerIPs: {{ $cfg.ip | quote }}
{{- end }}

{{/*
Listener(s) of the web Gateway that the app HTTPRoutes attach to.
*/}}
{{- define "tis.gateway.webSections" -}}
{{- $tls := .Values.gateway.web.tls -}}
{{- if and $tls.enabled $tls.redirectHttp -}}
https
{{- else if $tls.enabled -}}
http https
{{- else -}}
http
{{- end -}}
{{- end }}

{{/*
parentRefs block for app HTTPRoutes on the web Gateway.
*/}}
{{- define "tis.gateway.webParentRefs" -}}
parentRefs:
{{- range (include "tis.gateway.webSections" . | splitList " ") }}
  - name: {{ $.Values.gateway.web.name }}
    sectionName: {{ . }}
{{- end }}
{{- with .Values.gateway.web.hostname }}
hostnames:
  - {{ . | quote }}
{{- end }}
{{- end }}
