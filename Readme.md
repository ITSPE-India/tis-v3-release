# TIS v3 Release: Architecture, Deployment and Production Guide

Deployment repository for **TIS v3**, ITSPE's traffic management platform (ATCS adaptive signal
control, ATMS, GPS and public transport tracking, VMS, detectors, enforcement), running on an
on-premises MicroK8s cluster on Proxmox.

This branch, `sand-office`, is the **office sandbox cluster**. ArgoCD watches this branch, so
**every push to `sand-office` is a deployment**.

## Contents

1. [Overview](#1-overview)
2. [Architecture at a glance](#2-architecture-at-a-glance)
3. [Infrastructure layer: Proxmox and Terraform](#3-infrastructure-layer-proxmox-and-terraform)
4. [Cluster layer: MicroK8s and Ansible](#4-cluster-layer-microk8s-and-ansible)
5. [Shared platform services](#5-shared-platform-services)
6. [Application layer](#6-application-layer)
7. [Networking and traffic](#7-networking-and-traffic)
8. [Storage](#8-storage)
9. [Data layer](#9-data-layer)
10. [Delivery: GitOps and releases](#10-delivery-gitops-and-releases)
11. [Observability](#11-observability)
12. [Security](#12-security)
13. [High availability and disaster recovery](#13-high-availability-and-disaster-recovery)
14. [Deployment guide](#14-deployment-guide)
15. [Operations quick reference](#15-operations-quick-reference)
16. [Production readiness roadmap](#16-production-readiness-roadmap)
17. [Known issues](#17-known-issues)

Every architecture section has two parts: **How it works today**, then **Production-ready
suggestions** with a diagram of the target state.

---

## 1. Overview

### 1.1 Repository layout

| Path | What it is | How it is applied |
|---|---|---|
| `terraform/server-setup/` | Proxmox VMs for the sand-office cluster | `terraform apply` (manual); state is committed |
| `ansible-playbook/` | MicroK8s install and shared platform services | `ansible-playbook` (manual) |
| `tis/` | Core TIS Helm chart (APIs, receivers, platform adapters, GUI) | ArgoCD app `tis`, auto-sync |
| `itspe-fast/` | FAST signal optimisation (SUMO based) | ArgoCD app `fast`, auto-sync |
| `predex/` | Predex: SUMO simulation and incident prediction API | `helm upgrade --install` (manual) |
| `algo-v3/` | Algorithms v3: travel time and accident risk Celery workers | `helm upgrade --install` (manual) |
| `neptunev4/` | Neptune v4 fleet tracking (KSRTC TVM) | `helm upgrade --install` with gitignored `neptunev4/secrets.yaml` |
| `atms-k8s/` | Second cluster (ATMS): its own Terraform, Ansible and an older `tis` chart (v3.91) | manual |
| `.teleport/` | Teleport kube agent values (cluster `sand-office`) | `helm upgrade` (manual) |

### 1.2 Branches and environments

- Each remote branch is one site or deployment: `atcs-<city>`, `atms-*`, `pt-*`, `cepl`, `nayanam-release` and so on.
- `sand-office` is this cluster. ArgoCD tracks it.
- `master` is an unrelated legacy docker-compose history with no common ancestor. Do not open pull requests against it.

---

## 2. Architecture at a glance

```mermaid
flowchart TB
    subgraph clients["Users and field devices"]
        browser["Operators (browser)"]
        devices["Field devices<br/>junction controllers, GPS, VASD, ATCC, VIDS"]
        extapps["External clients<br/>mobile apps, integrations"]
    end

    subgraph proxmox["Proxmox VE hosts sand1 and sand2"]
        subgraph k8s["MicroK8s 1.34 HA cluster"]
            edge["Edge<br/>ingress-nginx today, Envoy Gateway next<br/>LB IP 192.168.75.200"]
            subgraph appsns["Namespace default: applications"]
                tis["tis chart<br/>APIs, receivers, platform, GUI"]
                fast["itspe-fast"]
                predex["predex (SUMO)"]
                algo["algo-v3"]
                neptune["neptunev4"]
            end
            subgraph platform["Shared platform services"]
                emqx["EMQX (MQTT)"]
                redis["Redis"]
                rqlite["rqlite"]
                obs["Prometheus, Alloy"]
                argocd["ArgoCD"]
            end
        end
    end

    subgraph external["Outside the cluster"]
        mysql[("MySQL<br/>192.168.75.112:3308")]
        nas[("TrueNAS NFS<br/>192.168.75.111")]
        registry["Docker registry<br/>38.109.10.122:5000"]
        loki["Loki<br/>38.109.10.127:3100"]
        github["GitHub<br/>branch sand-office"]
        teleport["Teleport proxy"]
    end

    browser --> edge
    extapps --> edge
    devices --> edge
    edge --> tis
    edge --> fast
    tis --> mysql
    tis --> redis
    tis --> emqx
    fast --> mysql
    predex --> mysql
    appsns -. "volumes" .-> nas
    k8s -. "pull images" .-> registry
    obs -. "logs" .-> loki
    argocd -. "watch" .-> github
    teleport -. "kubectl, admin apps" .-> k8s
```

The system is built in three layers, each with its own tool:

```mermaid
flowchart LR
    tf["1. Terraform<br/>terraform/server-setup"] -->|"VMs + cloud-init"| vms["Ubuntu 24.04 VMs"]
    vms --> ans["2. Ansible<br/>ansible-playbook/"]
    ans -->|"MicroK8s, NFS CSI, MetalLB,<br/>platform Helm releases"| cluster["MicroK8s cluster"]
    cluster --> argo["ArgoCD"]
    git["3. git push sand-office"] --> argo
    argo -->|"helm template + apply"| gitops["tis, fast"]
    manual["helm upgrade (manual)"] --> others["predex, algo-v3, neptunev4"]
```

---

## 3. Infrastructure layer: Proxmox and Terraform

### How it works today

- **Provider:** Terraform with `bpg/proxmox` 0.83.0 creates VMs on the Proxmox cluster (API `192.168.75.122:8006`).
- **Module:** each VM is a copy of `modules/vm`. It imports the Ubuntu 24.04 (noble) cloud image and gives the VM a static IP.
- **cloud-init:** installs `qemu-guest-agent`, `openssh-server` and `nfs-common`, and turns on SSH password login.
- **State:** stored locally in `terraform.tfstate`, which is committed to git.

| VM | Proxmox host | IP | vCPU / RAM / disk | Role |
|---|---|---|---|---|
| sand-office-master1 | sand1 | .101 | 4 / 4 GB / 50 GB | control plane |
| sand-office-master2 | sand2 | .102 | 4 / 4 GB / 50 GB | control plane |
| sand-office-master3 | sand1 | .103 | 4 / 4 GB / 50 GB | control plane |
| sand-office-worker1 | sand1 | .113 | 8 / 8 GB / 100 GB | worker |
| sand-office-worker2 | sand1 | .115 | 8 / 8 GB / 100 GB | worker |
| sand-office-worker3 | sand2 | .116 | 8 / 8 GB / 100 GB | worker |
| sand-office-worker4 | sand2 | .117 | 8 / 8 GB / 100 GB | worker |
| sumo-server | sand2 | .118 | 16 / 32 GB / 100 GB | dedicated worker for predex (SUMO) |
| osrm-server | sand2 | .140 | 16 / 12 GB / 200 GB | not in the cluster |
| test-server2 | sand2 | .120 | 8 / 12 GB / 200 GB | not in the cluster |

All IPs are in `192.168.75.0/24`.

```mermaid
flowchart TB
    subgraph sand1["Proxmox host sand1"]
        m1["master1 .101"]
        m3["master3 .103"]
        w1["worker1 .113"]
        w2["worker2 .115"]
    end
    subgraph sand2["Proxmox host sand2"]
        m2["master2 .102"]
        w3["worker3 .116"]
        w4["worker4 .117"]
        sumo["sumo-server .118"]
        osrmvm["osrm-server .140"]
        testvm["test-server2 .120"]
    end
    tfcode["Terraform<br/>local state in git"] --> sand1
    tfcode --> sand2
    nas[("TrueNAS .111")]
    mysql[("MySQL .112")]
```

### Production-ready suggestions

1. **Spread the control plane across three failure domains.** master1 and master3 are both on `sand1`, so losing that host loses dqlite quorum and the whole control plane goes down. Two hosts can never hold three masters safely: add a third Proxmox host, with one master per host.
2. **Use remote Terraform state with locking**, for example an S3-compatible bucket on MinIO or TrueNAS. Remove `terraform.tfstate*` from git, because it contains VM passwords.
3. **Take secrets out of `providers.tf`.**
   - Use the `PROXMOX_VE_API_TOKEN` environment variable or Vault.
   - Use a least-privilege Proxmox API user, not `root@pam`.
   - Use SSH keys instead of passwords.
4. **Use SSH keys only.** Set `ssh_authorized_keys` in cloud-init and drop the `PasswordAuthentication yes` override.
5. **Replace the copy-pasted VM modules with one module and `for_each`** over a VM map. Generate the Ansible inventory from the Terraform outputs.
6. **Back up VMs with Proxmox Backup Server**, and turn on Proxmox HA for critical VMs.
7. **Pin the cloud image** by checksum or release date, so rebuilds are reproducible.

```mermaid
flowchart TB
    subgraph tfx["Terraform"]
        code["One VM module, for_each over a map"]
        state[("Remote state + locking")]
        secretsrc["Secrets from env or Vault<br/>API token, SSH keys"]
    end
    subgraph pve1["Proxmox host 1"]
        a1["master1"]
        b1["worker1"]
        c1["worker2"]
    end
    subgraph pve2["Proxmox host 2"]
        a2["master2"]
        b2["worker3"]
        c2["worker4"]
    end
    subgraph pve3["Proxmox host 3 (new)"]
        a3["master3"]
        b3["worker5"]
        s3["sumo-server"]
    end
    pbs[("Proxmox Backup Server")]
    secretsrc --> code
    code --> state
    code --> pve1
    code --> pve2
    code --> pve3
    code -->|"outputs"| inv["Generated Ansible inventory"]
    pve1 -. "nightly backups" .-> pbs
    pve2 -.-> pbs
    pve3 -.-> pbs
```

---

## 4. Cluster layer: MicroK8s and Ansible

### How it works today

Run the playbooks from `ansible-playbook/`, which uses `inventory.yml` and `group_vars/all.yml`:

| Playbook | What it does |
|---|---|
| `playbooks/install_microk8s.yml` | Installs MicroK8s `1.34/stable` from snap. Joins masters (idempotent), enables `ha-cluster` and joins workers. Installs kubectl and k9s, then fetches the kubeconfig. Taints the masters `NoSchedule`, scales CoreDNS to 2, and taints and labels `sumo-server` |
| `playbooks/private-registry-setup.yml` | Configures containerd for the plain-HTTP registry `38.109.10.122:5000`, then restarts MicroK8s |
| `playbooks/nfs.yml` | Installs `csi-driver-nfs` and the StorageClasses `nfs-dynamic-sc` (Delete) and `nfs-static-sc` (Retain) |
| `playbooks/mk8s-addons.yml` | Enables the `rbac`, `hostpath-storage`, `metrics-server` and `metallb` addons. The MetalLB pool is `.200` and `.100` |
| `playbooks/cron-k8s-maintenance.yml` | Hourly `pkill k9s`; nightly restart of Calico at 23:00 |
| `playbooks/restart-masters.yaml` | `microk8s stop && start` on all masters |

```mermaid
flowchart LR
    subgraph cp["Control plane, tainted NoSchedule"]
        m1["master1"]
        m2["master2"]
        m3["master3"]
    end
    subgraph workers["General workers"]
        w1["worker1"]
        w2["worker2"]
        w3["worker3"]
        w4["worker4"]
    end
    subgraph dedicated["Dedicated node"]
        s["sumo-server<br/>taint node-role.kubernetes.io/sumo=only<br/>label role=sumo-server"]
    end
    m1 <-->|"dqlite"| m2
    m2 <-->|"dqlite"| m3
    apppods["App pods"] --> workers
    predexpods["predex pods<br/>nodeSelector + toleration"] --> s
```

### Production-ready suggestions

1. **Do rolling maintenance, never all nodes at once.** `restart-masters.yaml` stops every master at the same time, which is a full control-plane outage. Use `serial: 1` with cordon, drain, restart and uncordon.
2. **Control snap auto-refresh.** Snaps update themselves inside a channel, which can restart Kubernetes on a node at any time. Set `snap set system refresh.timer=...` to a maintenance window, or hold refreshes, and upgrade deliberately.
3. **Back up the datastore** with `microk8s dbctl backup` before every cluster change, and on a schedule.
4. **Fix root causes instead of cron restarts.** The nightly Calico restart and the hourly k9s kill hide real problems. Monitor Calico and node memory instead.
5. **Make the worker join idempotent**, as the master join already is. Also remove `warn: false` from `nfs.yml`, because ansible-core 2.14 and later reject it.
6. **Requests, quotas and priorities.** Give every container resource requests. Add a `LimitRange` and `ResourceQuota` per namespace, and `PriorityClass`es for critical pods such as tis-api-grpc and tis-platform.
7. **Registry.** Replace the plain-HTTP registry with Harbor or another registry with TLS and auth. Mirror the Docker Hub images too: busybox, nginx, martin and rq-dashboard are pulled from Docker Hub with `latest` tags.
8. **Upgrades.** Move one minor version at a time, rehearsed on a non-production cluster first.

```mermaid
flowchart LR
    start(["Maintenance window"]) --> bk["microk8s dbctl backup"]
    bk --> cordon["kubectl cordon node"]
    cordon --> drain["kubectl drain node<br/>PDBs keep 1+ replica up"]
    drain --> work["snap refresh, OS patches, reboot"]
    work --> ready{"Node Ready?"}
    ready -->|"yes"| uncordon["kubectl uncordon"]
    uncordon --> next["Next node, serial: 1"]
    ready -->|"no"| stop["Stop and investigate"]
```

---

## 5. Shared platform services

### How it works today

All of these are installed by playbooks in `ansible-playbook/playbooks/tis_services/`. Their values live in `config/`.

| Service | Namespace | Playbook | Version | Purpose | Notes |
|---|---|---|---|---|---|
| ingress-nginx | ingress-nginx | `nginx.yml` | chart 4.12.1 | Current edge on LB `.200` | Retired upstream (March 2026); being replaced |
| Envoy Gateway | envoy-gateway-system | `envoy-gateway.yml` | v1.10.1 | Gateway API edge (new) | See [section 7](#7-networking-and-traffic) |
| cert-manager | cert-manager | `cert-manager.yml` | v1.21.1 | TLS certificates, internal CA | New |
| EMQX | emqx | `emqx.yml` | chart unpinned | MQTT broker, 3 replicas | Default dashboard login; no client authentication configured |
| Redis | redis | `redis.yml` | Bitnami chart 20.11.4 | Cache, pub/sub, RQ and Celery broker | Standalone, auth off, image `itspe/redis-cluster-json:latest` |
| rqlite | rqlite | `rqlite.yml` | chart 1.15.1 | Distributed SQLite used by tis-api | 1 replica, **persistence disabled** |
| Prometheus | monitoring | `prometheus.yaml` | chart 27.45.0 | Metrics, 7 days retention | Alertmanager disabled |
| Grafana Alloy | alloy | `alloy.yaml` | chart 1.4.0 | Ships pod logs to Loki `38.109.10.127` | |
| KEDA | keda | `keda.yml` | chart 2.18.1 | Event-driven autoscaling | Installed, not used yet |
| ArgoCD | argo | `argocd.yaml` | chart 9.1.4 | GitOps for `tis` and `fast` | |
| rq-dashboard | rq-dashboard | `rq-dashboard.yml` | image `latest` | RQ queue UI | |
| Portainer | portainer | values only (`config/portainer.yaml`) | 2.39.0 | Cluster UI | |
| Teleport agent | n/a | `.teleport/prod-cluster-values.yaml` | n/a | Remote kubectl and app access | |
| csi-driver-nfs | kube-system | `nfs.yml` | chart unpinned | NFS volumes | |
| MetalLB | metallb-system | MicroK8s addon | n/a | LoadBalancer IPs | |

```mermaid
flowchart LR
    subgraph appsx["Applications"]
        tisapps["tis services"]
        celeryapps["fast, predex, algo-v3"]
        rqw["RQ workers"]
    end
    subgraph emqxns["emqx"]
        emqx["EMQX x3"]
    end
    subgraph redisns["redis"]
        redis[("Redis standalone")]
    end
    subgraph rqlitens["rqlite"]
        rql[("rqlite x1")]
    end
    subgraph mon["monitoring, alloy"]
        prom["Prometheus"]
        alloy["Alloy"]
    end
    subgraph argons["argo"]
        argocd["ArgoCD"]
    end
    tisapps --> emqx
    tisapps --> redis
    tisapps --> rql
    celeryapps --> redis
    rqw --> redis
    rqdash["rq-dashboard"] --> redis
    prom -. "scrape" .-> appsx
    alloy -. "tail logs" .-> appsx
    alloy --> loki["Loki (external)"]
    argocd -->|"sync"| tisapps
```

### Production-ready suggestions

1. **Redis.**
   - Turn on auth (password or ACLs).
   - Run a primary with replicas and Sentinel (or Valkey).
   - Use AOF persistence for the queue data.
   - Split the queue/broker Redis from the cache Redis.
   - Pin the image tag instead of `latest`.
   - Never expose Redis outside the cluster.
2. **EMQX.**
   - Change the default dashboard login.
   - Add client authentication for devices (username/password, JWT or X.509) and per-topic ACLs.
   - Use real certificates on 8883.
   - Pin the chart version.
3. **rqlite.** Turn on persistence and run 3 replicas for quorum. Today its data is lost on every pod restart.
4. **Monitoring.** Enable Alertmanager, add Grafana and exporters, and route alerts to Grafana OnCall (see [section 11](#11-observability)).
5. **Pin every chart version.** EMQX and csi-driver-nfs are unpinned today, so a re-run can upgrade them silently.
6. **Manage platform services with ArgoCD (app-of-apps).** Ansible then only bootstraps the cluster and ArgoCD, and every change goes through Git review.
7. **Use KEDA.** Scale RQ and Celery workers on queue length (the KEDA Redis list scaler) instead of fixed replica counts.

```mermaid
flowchart TB
    gitp["Git: platform folder"] --> argo["ArgoCD app-of-apps"]
    argo --> eg["Envoy Gateway"]
    argo --> cm["cert-manager"]
    argo --> emqx["EMQX x3<br/>client auth, topic ACLs, TLS"]
    argo --> redisha["Redis or Valkey<br/>primary + replicas + Sentinel, ACLs"]
    argo --> rq3["rqlite x3, persistent"]
    argo --> mon["Prometheus + Alertmanager + Grafana"]
    argo --> keda["KEDA"]
    keda -->|"scale on queue length"| workers["RQ and Celery workers"]
    workers --> redisha
    mon -->|"alerts"| oncall["Grafana OnCall"]
```

---

## 6. Application layer

All application charts deploy into namespace `default`. The `tis` chart must be installed first,
because it creates two things the other charts reuse:

- the shared `uploads` volume
- the `itspe-logger-config` ConfigMap

### 6.1 `tis` chart (core platform)

#### How it works today

| Component | Kind | Image / command | Port | Role |
|---|---|---|---|---|
| tis-api-grpc | Deployment, HPA 4-8 (memory 90%), PDB 2 | `tis-api:sand` / `tis-api-grpc` | 50051 | Main gRPC backend: MySQL, Redis, MQTT |
| tis-api | Deployment, 1 replica | same image / `tis-api-web` | 7000 | REST API (`/tis/docs`), calls tis-api-grpc |
| services-api-grpc | Deployment, HPA 4-8 | `services-api:sand` | 50055 | Receivers and adapters: GPS, SPD, ATCS faults, SSM, ANPR, SRM signal priority |
| vasd-receiver | Deployment | services-api image / `itspe-home-spd-receiver` | 1212 | Speed detector (VASD) HTTP receiver |
| tis-platform | StatefulSet, 1 pod, 7 containers | `platform-algo-container:sand` | 65432 (GPS) | See the list below |
| tis-web | StatefulSet, 1 pod | `tis-hhvm:v3.95.1` | 80 | HHVM operator GUI |
| tis-platform-rq-worker | Deployment x2 | platform image / `rq worker-pool` | n/a | Queues `ATCS_ControlSchedule`, `ATCS_JunctionSchedule`, `ATCS_ControlInstruction` |
| tis-api-rq-worker | Deployment x1 | tis-api image / `rq worker-pool` | n/a | Queue `ATCS` |
| gps-listner | Deployment | `tis-gps-listener:v2.111.0` | 65432 | GPS TCP intake, forwards to services-api (optional ETA service) |
| osrm | Deployment | `osrm-backend:latest` | 5000 | Routing (MLD), map data from `uploads/osrm-data` |
| martin-tileserver | Deployment | `maplibre/martin:latest` | 3000 (NodePort 30300) | Vector map tiles (`india.mbtiles`) |
| junction-proxy | Deployment | `nginx:stable-alpine` (stream) | 5101-5105 | TCP proxy to junction controllers J001-J005 (`192.168.75.214-219:5054`) for SVP signal priority |

The 7 containers in `tis-platform`, each running one binary from the platform image:

- `itspe-mqtt-listener`
- `itspe-home-nms-adapter`
- `itspe-home-telemetry`
- `itspe-home-atcs-utc-signal-sync`
- `itspe-home-atcs-junction-control-scheduler`
- `itspe-home-met-adapters`
- `itspe-home-gps-blackbox-tm77-IN-AIS140-adapter`

**How the services talk to each other:**

```mermaid
flowchart LR
    subgraph field["Field"]
        otu["Junction controllers (OTU)"]
        gps["GPS units (AIS140)"]
        vasd["Speed detectors (VASD)"]
        sensors["ATCC, VIDS, MET, NMS devices"]
    end
    subgraph tischart["tis chart"]
        web["tis-web :80"]
        api["tis-api :7000"]
        grpc["tis-api-grpc :50051<br/>HPA 4-8"]
        svc["services-api-grpc :50055<br/>HPA 4-8"]
        vr["vasd-receiver :1212"]
        gl["gps-listner :65432"]
        plat["tis-platform<br/>7 adapter containers"]
        rqp["tis-platform-rq-worker x2"]
        rqa["tis-api-rq-worker"]
        jp["junction-proxy :5101-5105"]
        osrm["osrm :5000"]
        martin["martin :30300"]
    end
    mysql[("MySQL")]
    redis[("Redis")]
    emqx["EMQX"]
    otu -->|"MQTT"| emqx
    sensors -->|"MQTT"| emqx
    vasd -->|"HTTP"| vr
    gps -->|"TCP"| gl
    gl -->|"gRPC"| svc
    vr -->|"gRPC"| svc
    emqx --> plat
    emqx --> svc
    plat -->|"gRPC"| grpc
    svc -->|"gRPC"| grpc
    web -->|"REST"| api
    web --> mysql
    api -->|"gRPC"| grpc
    grpc --> mysql
    grpc --> redis
    rqp --> redis
    rqa --> redis
    svc -->|"SRM signal priority"| jp
    jp -->|"TCP 5054"| otu
    web -. "browser" .-> osrm
    web -. "browser" .-> martin
```

**Startup order** is enforced by init containers that wait for their dependencies:

```mermaid
flowchart LR
    grpc["tis-api-grpc"] -->|"init: nc -z :50051"| api["tis-api"]
    api -->|"init: wget /tis/docs"| svc["services-api-grpc"]
    api --> vr["vasd-receiver"]
    api --> plat["tis-platform"]
    api --> rq["RQ workers"]
    api --> fast["itspe-fast pods"]
    api --> predex["predex pods"]
    api --> algo["algo-v3 pods"]
```

**How configuration reaches the pods:**

```mermaid
flowchart LR
    values["values.yaml<br/>common.mysql, redis, mqtt,<br/>serviceEndpoints, images"] -->|"tpl"| ini["configs/SERVICE/*.ini"]
    ini --> cms["ConfigMaps<br/>tis-api-config, services-api-config, ..."]
    cms -->|"subPath mount"| podcfg["/itspe-configs/config.ini<br/>in each container"]
    cms -->|"sha256 checksum annotation"| roll["Pod template changes,<br/>rolling restart"]
```

- Change `values.yaml` or a file in `configs/`, push, and ArgoCD rolls the affected pods.
- Images use mutable tags such as `:sand` with `imagePullPolicy: Always`. A new image under the same tag is only picked up when the pods restart: `kubectl rollout restart deploy/<name>`.

#### Production-ready suggestions

1. **Make replicas, autoscaling and PDBs consistent.**
   - `tis-api` runs 1 replica, but its PDB requires 2, so it can never be evicted. Add an HPA of 2-4; the `tisApiWeb` values exist but are unused.
   - `tis-web` and `tis-platform` are single pods.
2. **Fix the autoscalers.** The HPAs scale on *memory utilization*, but the memory requests are empty, so Kubernetes cannot compute utilization. Set requests on every container; CPU is usually a better HPA signal for gRPC.
3. **Split `tis-platform` into one Deployment per adapter.** Each adapter can then be rolled out, scaled and monitored on its own. Keep singletons (the scheduler) at 1 replica, or add leader election.
4. **Use immutable image tags** (`v3.95.1`, never `:sand` or `latest`), bumped through Git. Then every deployment is reproducible and can be rolled back.
5. **Move secrets out of the `configs/*.ini` files** into Kubernetes Secrets fed by External Secrets or Sealed Secrets (see [section 12](#12-security)).
6. **Write real health checks.**
   - services-api only checks that its TCP port is open.
   - The RQ workers have no probes at all.
   - gRPC services should use the standard gRPC health protocol.
7. **Graceful shutdown.** Add `terminationGracePeriodSeconds` and `preStop` hooks so in-flight RPCs and jobs finish during rollouts.
8. **Pod security.** Use `runAsNonRoot`, drop Linux capabilities, and make the root filesystem read-only where the app allows.
9. **Remove site-specific values from templates.** The junction IPs, the NFS server and the health-check credentials belong in values.

```mermaid
flowchart TB
    gw["Envoy Gateway"] --> api["tis-api<br/>HPA 2-4, PDB 1"]
    gw --> grpc["tis-api-grpc<br/>HPA 4-8 on CPU, requests set"]
    gw --> web["tis-web x2, PDB 1"]
    subgraph platsplit["tis-platform as separate Deployments"]
        p1["mqtt-listener"]
        p2["nms-adapter"]
        p3["telemetry"]
        p4["atcs-signal-sync"]
        p5["junction-scheduler<br/>singleton or leader election"]
        p6["met-adapters"]
        p7["ais140-adapter"]
    end
    keda["KEDA"] -->|"queue length"| rq["RQ workers"]
    eso["External Secrets"] -->|"Secrets"| grpc
    eso --> api
    eso --> platsplit
    grpc --> health["gRPC health checks,<br/>graceful shutdown"]
```

### 6.2 Analytics charts: `itspe-fast`, `predex`, `algo-v3`

#### How it works today

- **itspe-fast (FAST):** traffic signal optimisation using SUMO simulation.
  - `fast-api` serves port 8000 and `/evaluation_api`.
  - Celery workers `fast-api-worker` (queue `model_updation`) and `fast-offline-atflo` (queue `offline_Atflo`), plus `fast-api-beat`.
  - Databases: `transit`, `transit_audit`, `htms`, `htms_tvm`.
- **predex:** the SUMO API (`predex-api:8000`) with a Celery worker and beat.
  - All three pods are pinned to `sumo-server` (nodeSelector plus toleration).
  - The incident model is scheduled at 02:00.
  - tis-web calls it as `SUMO_API`.
- **algo-v3:** Celery beat plus 8 queue workers.
  - Travel time: Google, TomTom and JioXplore adapters, at link and route level.
  - Accident risk: model training and dynamic prediction.
  - Accident analysis.
  - It uses a different registry (`103.110.127.42`) and an external memcache.

```mermaid
flowchart LR
    subgraph sumonode["sumo-server node"]
        pa["predex-api :8000"]
        pw["predex-worker"]
        pb["predex-beat"]
    end
    subgraph gen["General workers"]
        fa["fast-api :8000"]
        fw["fast-api-worker<br/>model_updation"]
        fo["fast-offline-atflo<br/>offline_Atflo"]
        fb["fast-api-beat"]
        ab["algo-v3-beat"]
        aw["algo-v3 workers x8<br/>travel time, risk, accidents"]
    end
    broker[("Redis, Celery broker")]
    tisapi["tis-api, tis-api-grpc"]
    mysql[("MySQL")]
    uploads[("uploads volume")]
    web["tis-web"] -->|"SUMO_API"| pa
    web -->|"FAST_API"| fa
    fb --> broker
    pb --> broker
    ab --> broker
    broker --> fw
    broker --> fo
    broker --> pw
    broker --> aw
    fa --> tisapi
    aw --> tisapi
    pa --> mysql
    fa --> mysql
    fw --> uploads
    pw --> uploads
```

#### Production-ready suggestions

1. **Put predex and algo-v3 under ArgoCD** like `tis` and `fast`, so nothing is deployed by hand.
2. **Fix the shared log volumes.** One `ReadWriteOnce` log volume is mounted by many Deployments: 9 for algo-v3, 4 for fast, 3 for predex. It only works because NFS doesn't enforce RWO. Log to stdout instead, or use one volume per workload.
3. **Fix the single-replica PDBs.** A PDB with `minAvailable: 1` on a 1-replica Deployment blocks every node drain. Use `maxUnavailable: 1` for singletons.
4. **Autoscale Celery workers with KEDA** on queue length. predex-worker requests 10 GiB of memory per replica, so scale it to zero when idle.
5. **algo-v3 cleanup.** Pull from the same registry as everything else, and run memcache in the cluster instead of on the external host.

```mermaid
flowchart LR
    argo["ArgoCD"] --> fastx["itspe-fast"]
    argo --> predexx["predex"]
    argo --> algox["algo-v3"]
    queue[("Queue Redis")] -->|"list length"| keda["KEDA ScaledObjects"]
    keda -->|"0..N"| pw["predex-worker"]
    keda -->|"1..N"| fw["fast workers"]
    keda -->|"1..N"| aw["algo-v3 workers"]
    pw -->|"stdout"| alloy["Alloy"]
    fw -->|"stdout"| alloy
    aw -->|"stdout"| alloy
```

### 6.3 `neptunev4` (fleet tracking)

#### How it works today

Neptune v4 tracks the KSRTC TVM fleet:

| Part | Exposed as |
|---|---|
| Vite frontend | NodePort 30080 |
| API | NodePort 30000 |
| Tracker: AIS140 GPS on 65433 | NodePort 31433 |
| Tracker: Ruptela GPS on 65434 | NodePort 31434 |

Secrets come from the gitignored `neptunev4/secrets.yaml`, passed with `-f`. Map tiles come from a martin server at `192.168.75.90:3000`.

```mermaid
flowchart LR
    bus["Bus GPS units<br/>AIS140, Ruptela"] -->|"TCP 31433, 31434"| tr["neptune tracker"]
    user["Depot users"] -->|"HTTP 30080"| fe["neptune frontend"]
    fe -->|"HTTP 30000"| napi["neptune api"]
    tr --> db[("Tracker database<br/>TRACKER_DB_URL secret")]
    napi --> db
    fe -->|"tiles"| tiles["martin tiles"]
```

#### Production-ready suggestions

1. **Use unique selector labels.** The current `app: frontend`, `app: api` and `app: tracker` labels clash with any other release in the namespace. Use `app.kubernetes.io/name` plus `app.kubernetes.io/instance`.
2. **Move the NodePorts behind the gateway.** The frontend and API become HTTPRoutes on their own hostname. The tracker ports become TCPRoutes on the device gateway.
3. **Add probes, resources and a PDB**, and put the chart under ArgoCD. Keep secrets in External Secrets rather than a local file.
4. **Confirm the frontend image reads `VITE_*` variables at runtime.** Vite normally builds them into the bundle at build time.

```mermaid
flowchart LR
    gw["tis-gateway"] -->|"HTTPRoute neptune host"| fe["frontend"]
    gw -->|"HTTPRoute neptune-api host"| napi["api"]
    dgw["device-gateway"] -->|"TCPRoute 65433, 65434"| tr["tracker"]
    eso["External Secrets"] --> napi
    eso --> tr
```

---

## 7. Networking and traffic

### How it works today

MetalLB gives ingress-nginx the LAN IP `192.168.75.200`.

- Three paths go through Kubernetes Ingress: `/gui`, `/uploads` and `/models` (to tis-web) and `/evaluation_api` (to fast-api).
- Everything else is **raw TCP passthrough** through the nginx `tcp:` map in `config/nginx-values.yaml`.
- Inside the cluster, services find each other through Kubernetes DNS (`tis-api-grpc:50051`, `emqx.emqx.svc.cluster.local`, and so on).

```mermaid
flowchart LR
    lan["LAN clients and devices"] --> lb["MetalLB 192.168.75.200"]
    lb --> nginx["ingress-nginx, 1 replica"]
    nginx -->|"/gui /uploads /models"| web["tis-web"]
    nginx -->|"/evaluation_api"| fast["fast-api"]
    nginx -->|"TCP 7000"| api["tis-api"]
    nginx -->|"TCP 50051"| grpc["tis-api-grpc"]
    nginx -->|"TCP 50055"| svc["services-api-grpc"]
    nginx -->|"TCP 1883 8883 8083 8084"| emqx["EMQX"]
    nginx -->|"TCP 6379"| redis["Redis, no auth"]
    nginx -->|"TCP 8080 9000 9181"| admin["ArgoCD, Portainer, rq-dashboard"]
    nginx -->|"TCP 8000 8888 1212"| more["fast-api, tis-web, vasd-receiver"]
    lan -->|"NodePorts 30300 30000 30080 31433 31434"| np["martin, neptunev4"]
```

Problems with this setup:

- **No security fixes:** upstream ingress-nginx is retired, so it gets none.
- **Single replica:** one controller pod carries all external traffic.
- **gRPC pinned to one pod:** TCP passthrough sends each gRPC client connection to a single pod, so the 4-8 replicas the autoscaler adds don't help those clients.
- **Too much exposed:** Redis and the admin UIs are open to the LAN.
- **No TLS:** nothing is encrypted at the edge.

### Production-ready suggestions: Gateway API on Envoy Gateway

This is already implemented in the charts behind `gateway.enabled` (see the `gateway:` block in
`tis/values.yaml` and the runbook in [section 14](#step-4-gateway-api-migration-ingress-nginx-to-envoy-gateway)).

| Old nginx entry on `.200` | New |
|---|---|
| `/gui`, `/uploads`, `/models`, `/evaluation_api` | HTTPRoutes on the web gateway (80, later 443) |
| 7000, 8000, 8888, 1212 | Same ports, HTTP listeners on the web gateway |
| 50051, 50055 | Same ports, GRPCRoutes that balance each RPC across all pods |
| 1883, 8883, 8083, 8084 | Same ports, TCP passthrough to EMQX; devices can move to the device gateway later |
| 8080 ArgoCD, 9000 Portainer, 9181 rq-dashboard | Teleport app access |
| 6379 Redis | Removed |

```mermaid
flowchart LR
    users["Browsers, API clients"] --> webip["192.168.75.200"]
    olddev["Field devices, current config"] --> webip
    newdev["Re-pointed field devices"] --> devip["Device gateway IP"]
    admins["Admins"] --> tp["Teleport"]
    subgraph eg["Envoy Gateway, 2+ replicas each"]
        wgw["tis-gateway<br/>80/443 + legacy ports"]
        dgw["device-gateway<br/>1883/8883 + CIDR allowlist"]
    end
    webip --> wgw
    devip --> dgw
    wgw -->|"HTTPRoute"| httpsvc["tis-web, tis-api, fast-api, vasd"]
    wgw -->|"GRPCRoute, per-RPC balancing"| grpcsvc["tis-api-grpc, services-api-grpc"]
    wgw -->|"TCPRoute"| emqx["EMQX"]
    dgw -->|"TCPRoute"| emqx
    tp --> admin["ArgoCD, Portainer, rq-dashboard"]
```

Further hardening, once the gateway is live:

1. **TLS on 443.** Use cert-manager with the internal CA, or Let's Encrypt for public names, and redirect HTTP to HTTPS.
2. **Close the legacy ports** once clients use hostnames on 443.
3. **Rate limits** on login, OTP and SMS endpoints (`gateway.web.rateLimit`).
4. **Use DNS names instead of IPs** for users and devices. Put field devices on their own VLAN that only reaches the device gateway.
5. **NetworkPolicies.** Calico, the MicroK8s default network plugin, enforces them. Deny by default in each namespace, and allow only the paths the apps need:

```mermaid
flowchart LR
    subgraph egns["envoy-gateway-system"]
        envoy["Envoy proxies"]
    end
    subgraph appns["default"]
        front["tis-web, tis-api, fast-api"]
        back["tis-api-grpc, services-api"]
        work["workers, adapters"]
    end
    subgraph datans["redis, emqx, rqlite"]
        r[("Redis")]
        e["EMQX"]
    end
    envoy -->|"allow"| front
    envoy -->|"allow"| back
    envoy -->|"allow MQTT"| e
    front --> back
    work --> back
    back --> r
    work --> r
    work --> e
    other["anything else"] -. "deny by default" .-> r
```

Cutover sequence:

```mermaid
sequenceDiagram
    participant Ops
    participant Git as Git sand-office
    participant Argo as ArgoCD
    participant EG as Envoy Gateway
    participant LB as MetalLB
    participant NG as ingress-nginx
    Ops->>Git: gateway.enabled=true, web.ip=test IP
    Git->>Argo: sync
    Argo->>EG: Gateway, routes, policies
    EG->>LB: request test IP
    Ops->>EG: test GUI, APIs, gRPC, MQTT on test IP
    Ops->>Git: web.ip=192.168.75.200
    Argo->>EG: update Service (waits for the IP)
    Ops->>NG: helm uninstall ingress-nginx
    LB->>EG: assign 192.168.75.200
    Ops->>EG: re-test on .200
    Note over Ops,NG: Rollback: revert the commit and re-run nginx.yml
```

---

## 8. Storage

### How it works today

The TrueNAS server at `192.168.75.111` provides two NFS exports:

- **static-data:** a hand-made PersistentVolume `uploads` (200 Gi, `ReadWriteMany`, Retain, `nfs-static-sc`). Every app mounts it at `/uploads`. Subfolders include `models/`, `enforcementUploads/`, `situationUploads/`, `spdUploads/`, `anpr_uploads/`, `osrm-data/`, `waze/` and `violation_images/`.
- **dynamic-data:** the `nfs-dynamic-sc` StorageClass (csi-driver-nfs, reclaim policy **Delete**) holds:
  - one log volume per service, mounted at `/itspe-logs` and written by `itspelogger`
  - `tis-platform-cache` (SQLite caches)
  - `martin-data` (map tiles)
  - Redis, EMQX and Prometheus data

```mermaid
flowchart LR
    subgraph nas["TrueNAS 192.168.75.111"]
        static[("static-data export")]
        dynamic[("dynamic-data export")]
    end
    pv["PV uploads 200Gi<br/>nfs-static-sc, Retain"] --> static
    pvcup["PVC uploads, RWX"] --> pv
    sc["StorageClass nfs-dynamic-sc<br/>csi-driver-nfs, Delete"] --> dynamic
    logs["Log PVCs per service"] --> sc
    cache["tis-platform-cache"] --> sc
    martin["martin-data"] --> sc
    infra["Redis, EMQX, Prometheus data"] --> sc
    appsall["tis, fast, predex, algo-v3 pods"] --> pvcup
    osrm["osrm, read-only osrm-data"] --> pvcup
```

### Production-ready suggestions

1. **Backups.**
   - Take hourly ZFS snapshots on TrueNAS and replicate them offsite.
   - Back up Kubernetes objects and volume data with Velero.
   - Test restores regularly.
2. **Protect data from GitOps deletes.**
   - ArgoCD runs with `prune: true` and a delete finalizer. Add `argocd.argoproj.io/sync-options: Prune=false,Delete=false` to the data PVCs, so a removed template or a deleted app never deletes data.
   - Use a Retain StorageClass for anything that must survive.
3. **Logs to stdout, not files on NFS.** This gives one log pipeline (Alloy to Loki), removes the NFS write load, and fixes the shared-RWO problem.
4. **Make storage highly available.** A single NAS is a single point of failure for uploads, Redis and every log. Use TrueNAS HA or a replicated standby.
5. **Fix the sizes and add capacity alerts.**
   - The RQ log PVCs request `3` (bytes); it should be `3Gi`.
   - Alert when a volume passes 80%.

```mermaid
flowchart LR
    subgraph clu["Cluster"]
        pods["Pods"] -->|"stdout"| alloy["Alloy"]
        pods --> pvc["Data PVCs<br/>Retain, Prune=false"]
        velero["Velero, daily"]
    end
    pvc --> nas[("TrueNAS primary")]
    nas -->|"hourly ZFS snapshots"| nas
    nas -->|"ZFS replication"| nas2[("Offsite or standby NAS")]
    velero -->|"objects + volume backups"| obj[("Object storage")]
    alloy --> loki["Loki"]
```

---

## 9. Data layer

### How it works today

- **MySQL** runs outside the cluster on `192.168.75.112`. Port 3308 serves this environment; the other ports on that host serve other sites.
  - Databases: `htms`, `htms_audit`, `htms_archive`, `ecb`, `policing`, `transit`, `transit_audit`, `htms_tvm`.
  - All services connect as `root`.
- **Redis** handles cache, pub/sub topics, the RQ queues (`ATCS*`) and the Celery broker for fast, predex and algo-v3.
- **rqlite** holds data that tis-api replicates.
- **SQLite caches** live on the `tis-platform-cache` volume.
- **BigQuery:** tis-platform exports to a BigQuery data warehouse.

```mermaid
flowchart LR
    subgraph mysqlhost["MySQL host 192.168.75.112"]
        my[("MySQL :3308<br/>htms, htms_audit, htms_archive,<br/>ecb, policing, transit, transit_audit, htms_tvm")]
    end
    grpc["tis-api, tis-api-grpc"] -->|"root"| my
    plat["tis-platform"] --> my
    svc["services-api"] --> my
    web["tis-web"] --> my
    fast["itspe-fast"] --> my
    predex["predex"] --> my
    redis[("Redis standalone<br/>cache, pub/sub, RQ + Celery queues")]
    grpc --> redis
    plat --> redis
    svc --> redis
    celery["Celery apps"] --> redis
    plat -->|"export"| bq[("BigQuery")]
```

### Production-ready suggestions

1. **MySQL high availability.** Run a primary with at least one replica (InnoDB Cluster, or async replication with automatic failover) behind a stable endpoint such as MySQL Router or ProxySQL. Today one VM is a single point of failure for the whole platform.
2. **Backups.**
   - Nightly full backups (xtrabackup) plus binlogs for point-in-time recovery.
   - Copy them offsite.
   - Rehearse a restore every month.
3. **Least privilege.**
   - One database user per service, with only the grants it needs.
   - No `root` for applications.
   - Credentials in Secrets, and TLS on connections.
4. **Isolate the sites** that share the `.112` host (ports 3306-3309), so one site's load can't starve another.
5. **Split Redis by role.** A persistent, authenticated Redis for queues; a separate Redis for cache; Sentinel for failover.
6. **Monitoring.** Run `mysqld_exporter` and `redis_exporter`, and enable the slow query log.

```mermaid
flowchart LR
    svcs["TIS services<br/>one DB user each"] --> router["MySQL Router or ProxySQL"]
    router -->|"writes"| primary[("MySQL primary")]
    router -->|"reads"| replica[("MySQL replica")]
    primary -->|"replication"| replica
    primary -->|"full + binlog"| backup[("Backups")]
    backup -->|"copy"| offsite[("Offsite")]
    svcs --> qredis[("Queue Redis<br/>AOF + auth")]
    svcs --> credis[("Cache Redis<br/>auth")]
    sentinel["Sentinel x3"] -.-> qredis
```

---

## 10. Delivery: GitOps and releases

### How it works today

```mermaid
flowchart LR
    dev["Developers build images<br/>push :sand or :v3.x tags"] --> reg["Registry 38.109.10.122:5000"]
    ops["Ops edits values.yaml<br/>image tags, config"] --> git["git push sand-office"]
    git --> argo["ArgoCD<br/>auto-sync, prune, self-heal"]
    argo -->|"tis, fast"| cluster["Cluster"]
    ops2["Ops"] -->|"helm upgrade, manual"| others["predex, algo-v3, neptunev4"]
    others --> cluster
    reg -->|"pulled on pod start"| cluster
```

- A release is usually a commit that bumps an image tag in a chart's `values.yaml`.
- Config changes roll pods automatically through the checksum annotations. An image pushed again under the same tag only rolls out when someone restarts the pods.
- Each site has its own branch with its own copy of the charts, so fixes have to be copied from branch to branch by hand.

### Production-ready suggestions

1. **CI on every pull request:**
   - `helm lint`
   - `helm template` plus kubeconform with the CRD schemas
   - yamllint
   - gitleaks secret scanning
   - Trivy config scanning
   - branch protection with required review before anything reaches a deployed branch
2. **Image pipeline:** build, Trivy scan, cosign sign, then push with an **immutable** version tag. Renovate or ArgoCD Image Updater then opens the values pull request, with the image pinned by digest.
3. **One chart, many sites.** Version the charts (bump `Chart.yaml`), keep one values file per site (for example `values-sand-office.yaml`), and generate one ArgoCD Application per site with an ApplicationSet. This replaces the branch per site.
4. **Promote the same artifact** from sandbox to staging to production.
5. **Everything in ArgoCD:** platform services, predex, algo-v3 and neptunev4. Use sync waves to apply CRDs and platform services before apps, and sync windows for production.

```mermaid
flowchart LR
    pr["Pull request"] --> ci["CI: helm lint, kubeconform,<br/>gitleaks, Trivy config"]
    ci -->|"review + merge"| main["main branch<br/>charts + values-SITE.yaml"]
    appcode["App repo"] --> build["Build image"]
    build --> scan["Trivy scan"]
    scan --> sign["cosign sign"]
    sign --> reg["Registry, TLS + auth<br/>immutable tags"]
    reg -->|"Renovate or Image Updater PR"| pr
    main --> appset["ArgoCD ApplicationSet"]
    appset --> sandbox["sand-office"]
    appset --> staging["staging site"]
    appset --> prod["production sites"]
```

---

## 11. Observability

### How it works today

- **Logs:**
  - Apps write log files through `itspelogger` to their `/itspe-logs` volume (rotated at midnight). Google Chat alerts are optional.
  - Alloy tails stdout from a fixed list of pods (`config/alloy-values.yaml`) and pushes it to the external Loki.
- **Metrics:** Prometheus (7 days retention) scrapes Kubernetes, kube-state-metrics, node-exporter and annotated pods. Alertmanager is disabled.
- **Alerts:** tis-api sends device and fault alerts to Grafana OnCall (the `[GRAFANA]` section of its config).

```mermaid
flowchart LR
    pods["App pods"] -->|"itspelogger files"| pvc[("Log volumes on NFS")]
    pods -->|"stdout"| alloy["Alloy"]
    alloy --> loki["Loki, external"]
    prom["Prometheus, 7d"] -->|"scrape"| kube["kube metrics, annotated pods"]
    tisapi["tis-api"] -->|"alert webhooks"| oncall["Grafana OnCall"]
```

### Production-ready suggestions

1. **Logs:** JSON to stdout for every app, collected by Alloy for every namespace (not a fixed pod list). Envoy access logs give per-route status, latency and client IP.
2. **Metrics and exporters:** Envoy (annotations already set in the EnvoyProxy template), `mysqld_exporter`, `redis_exporter`, EMQX's built-in Prometheus endpoint, and app `/metrics` endpoints.
3. **Alerting:** enable Alertmanager and route it to Grafana OnCall. Start with these rules:
   - pods crash-looping
   - an HPA stuck at its maximum
   - a volume above 80%
   - a certificate close to expiry
   - MySQL or Redis down
   - a queue backlog growing
   - the GPS packet rate dropping
4. **Dashboards and SLOs** in Grafana: golden signals (traffic, errors, latency, saturation) per service, plus device-online percentages.
5. **Tracing:** OpenTelemetry for the gRPC calls between tis-api, services-api and the platform, stored in Tempo.

```mermaid
flowchart LR
    subgraph signals["Signals"]
        appsig["Apps: JSON logs, /metrics, OTel traces"]
        envoy["Envoy: access logs + metrics"]
        exporters["mysqld, redis, EMQX exporters"]
        ksm["kube-state-metrics, node-exporter"]
    end
    appsig --> alloy["Alloy"]
    envoy --> alloy
    alloy --> loki["Loki"]
    alloy --> tempo["Tempo"]
    appsig --> prom["Prometheus"]
    envoy --> prom
    exporters --> prom
    ksm --> prom
    prom --> am["Alertmanager"]
    am --> oncall["Grafana OnCall"]
    loki --> grafana["Grafana dashboards + SLOs"]
    tempo --> grafana
    prom --> grafana
```

---

## 12. Security

### How it works today

| Area | Current state |
|---|---|
| Secrets in Git | Plaintext credentials are committed: database passwords, SMTP/SMS/WhatsApp/social tokens (`tis/configs/tis-api/*.ini`), a GCP service-account key (`tis-platform`), the ArgoCD repo SSH key, the Proxmox API token and root password (`providers.tf`), VM passwords (tfstate), the Teleport join token and the Ansible SSH password |
| Application auth | One static `auth-licence` / `auth-client` pair shared by every service and client |
| Database | All services use MySQL `root` |
| Exposure | Redis (no auth) and the admin UIs are reachable on the LAN; EMQX has its default dashboard login and no client authentication |
| Transport | No TLS at the edge; plain-HTTP registry |
| Hosts | SSH password login enabled by cloud-init |
| Cluster | No NetworkPolicies, no Pod Security Admission, Docker Hub images on `latest` |

### Production-ready suggestions

1. **Rotate every committed credential now.** Then remove them from Git history, add gitleaks to CI and a pre-commit hook, and treat this repository as compromised until rotation is done.
2. **Secrets management.** Use External Secrets Operator with Vault, or Sealed Secrets/SOPS as a simpler start. Charts then reference Secrets instead of embedding values in `.ini` files.
3. **Admin access through Teleport** with SSO and MFA, for both kubectl and the admin UIs (the `apps:` list in `.teleport/prod-cluster-values.yaml`).
4. **Network:** close Redis and the admin ports, add NetworkPolicies (deny by default), and use TLS at the gateway.
5. **Supply chain:** Harbor (TLS, auth, vulnerability scanning), signed images, pinned tags or digests, and a mirror for third-party images.
6. **Workload hardening:** Pod Security Admission (`baseline`, then `restricted`), non-root containers, least-privilege RBAC and ServiceAccounts, and a kube-bench CIS check.
7. **Application auth:** a separate API key per client, checked at the gateway (Envoy Gateway SecurityPolicy `apiKeyAuth`) or with JWT/OIDC, instead of one shared licence string.

```mermaid
flowchart LR
    vault["Vault"] --> eso["External Secrets Operator"]
    eso --> ksec["Kubernetes Secrets"]
    ksec --> pods["Pods"]
    gitclean["Git without secrets<br/>gitleaks in CI"] --> argo["ArgoCD"]
    argo --> pods
    admins["Admins, SSO + MFA"] --> teleport["Teleport"]
    teleport --> kapi["kube-apiserver, admin UIs"]
    harbor["Harbor: TLS, auth, scanning"] --> pods
    psa["Pod Security Admission"] -.-> pods
    netpol["NetworkPolicies, default deny"] -.-> pods
    gwauth["Gateway: TLS, API keys, rate limits"] --> pods
```

---

## 13. High availability and disaster recovery

### Single points of failure today

| Component | Today | If it fails | Target |
|---|---|---|---|
| Proxmox host `sand1` | Runs 2 of the 3 masters | Control plane down | 3 hosts, one master each |
| MySQL | One VM | Whole platform down | Primary + replica behind a router |
| TrueNAS | One NAS | Uploads, Redis and logs down | HA or replicated NAS, snapshots |
| ingress-nginx | 1 replica | All external traffic down | Envoy, 2+ replicas with a PDB |
| tis-platform | 1 pod, 7 adapters | All adapters stop | One Deployment per adapter |
| tis-web, tis-api | 1 pod each | GUI or REST down | 2+ replicas |
| Redis | Standalone | Queues, cache and pub/sub down | Sentinel or replication |
| rqlite | 1 replica, no persistence | Data lost on restart | 3 replicas, persistent |
| Registry | One external host | Pods can't start on new nodes | Harbor + mirror |

### Production-ready suggestions

1. **Set RPO and RTO targets per data set**, for example MySQL RPO 5 minutes and RTO 1 hour, and design the backups to meet them.
2. **Cluster state is already in Git.** A new cluster can be rebuilt by bootstrapping it with Ansible and pointing ArgoCD at the repository. Data comes back from backups.
3. **Rehearse the restore** at least quarterly: restore MySQL, the uploads volume and a Velero backup into a scratch cluster.

```mermaid
flowchart TB
    subgraph primarysite["Primary site"]
        k8s["MicroK8s<br/>3 masters on 3 hosts"]
        db[("MySQL primary + replica")]
        nas[("NAS with snapshots")]
    end
    subgraph drsite["DR / offsite"]
        objs[("Object storage<br/>Velero + DB backups")]
        nas2[("NAS replica")]
        gitrepo["Git: cluster config"]
    end
    k8s -->|"Velero daily"| objs
    db -->|"nightly full + binlog"| objs
    nas -->|"ZFS replication"| nas2
    gitrepo -->|"Ansible + ArgoCD rebuild"| newk8s["Rebuilt cluster"]
    objs -->|"restore"| newk8s
    nas2 -->|"remount"| newk8s
```

---

## 14. Deployment guide

### Prerequisites

- Access to the Proxmox cluster.
- Terraform 1.x, Ansible (ansible-core 2.14 or later, with the `kubernetes.core` collection), kubectl and Helm 3.
- SSH access to the VMs.

### Step 1: Infrastructure (Terraform)

```bash
cd terraform/server-setup
cp terraform.tfvars.example terraform.tfvars   # fill in VM settings; never commit this file
terraform init
terraform plan
terraform apply
```

Note the VM IPs and update `ansible-playbook/inventory.yml` to match.

### Step 2: Cluster and platform services (Ansible)

```bash
cd ansible-playbook
ansible-playbook playbooks/install_microk8s.yml
ansible-playbook playbooks/private-registry-setup.yml
kubectl get nodes          # wait until every node is Ready

ansible-playbook playbooks/nfs.yml
ansible-playbook playbooks/mk8s-addons.yml
ansible-playbook playbooks/tis_services/emqx.yml
ansible-playbook playbooks/tis_services/envoy-gateway.yml   # Gateway API (replaces ingress-nginx)
ansible-playbook playbooks/tis_services/cert-manager.yml    # TLS certificates for the gateway
ansible-playbook playbooks/tis_services/redis.yml
ansible-playbook playbooks/tis_services/rqlite.yml
ansible-playbook playbooks/tis_services/prometheus.yaml
ansible-playbook playbooks/tis_services/alloy.yaml
ansible-playbook playbooks/tis_services/argocd.yaml          # also creates the tis and fast ArgoCD apps
# legacy, only until the gateway cutover (Step 4):
ansible-playbook playbooks/tis_services/nginx.yml
```

### Step 3: Applications (Helm and ArgoCD)

1. Edit `tis/values.yaml`:
   - `common.*`: MySQL, Redis, MQTT and rqlite endpoints
   - `services.*`: images and resources
   - `serviceEndpoints.*`: service names and ports
2. `tis` and `itspe-fast` are deployed by ArgoCD from `sand-office`: commit and push. Without ArgoCD:
   ```bash
   helm upgrade --install tis ./tis -n default
   helm upgrade --install fast ./itspe-fast -n default
   ```
3. The other charts are manual:
   ```bash
   helm upgrade --install predex ./predex -n default
   helm upgrade --install algo-v3 ./algo-v3 -n default
   helm upgrade --install neptunev4 ./neptunev4 -n default -f neptunev4/secrets.yaml
   ```
4. Verify with `kubectl get pods` and `kubectl -n argo get applications`.

#### Chart files

| File | Purpose |
|---|---|
| `values.yaml` | All settings used by the templates |
| `configs/` | Application `.ini` and `.json` files, rendered with `tpl` into ConfigMaps |
| `templates/deployments.yaml`, `tis-platform-deployment.yml` | Workloads |
| `templates/services.yaml`, `hpa.yaml`, `pdb.yaml` | Services, autoscaling, disruption budgets |
| `templates/pv.yml`, `pvc.yaml` | The `uploads` volume and log/cache volumes |
| `templates/ingress.yaml`, `ing.yaml` | Old ingress-nginx rules (`legacyIngress.enabled`), removed at the gateway cutover |
| `templates/gateway/` | Gateway API resources (`gateway.enabled`): gateways, HTTP/gRPC/TCP routes, policies, certificate |

### Step 4: Gateway API migration (ingress-nginx to Envoy Gateway)

Everything is behind feature flags, so merging the chart changes alone changes nothing in the cluster.

1. **Install, with no traffic yet.** Pick a free LAN test IP and add it to `gateway_pool_ips` in `ansible-playbook/group_vars/all.yml`. Run `envoy-gateway.yml`, and `cert-manager.yml` if you want TLS.
2. **Parallel run.**
   - In `tis/values.yaml`, set `gateway.enabled: true` and `gateway.web.ip: <test IP>`.
   - In `itspe-fast/values.yaml`, set `gateway.enabled: true`.
   - Push; ArgoCD syncs. nginx keeps serving `.200`.
3. **Test against the test IP.**
    ```bash
    curl -I http://<test-ip>/gui/html/index.html
    curl -I http://<test-ip>:7000/tis/docs
    grpcurl -plaintext <test-ip>:50051 list               # if server reflection is enabled
    kubectl get gateway,httproute,grpcroute,tcproute -A   # all should be Accepted/Programmed
    ```
    Also check these by hand:
    - Upload a large file through the GUI.
    - Connect an MQTT client to `<test-ip>:1883`.
    - Post to VASD on port 1212.
    - Confirm Teleport app access works for ArgoCD, Portainer and rq-dashboard. This normally needs a DNS name with wildcard subdomains for the Teleport proxy, which is currently a bare IP (`38.109.10.122:3080`).
4. **Cutover** (a few seconds of downtime).
    - Set `gateway.web.ip: 192.168.75.200` and push. Envoy waits for the IP while nginx still holds it.
    - Run `helm -n ingress-nginx uninstall ingress-nginx`. MetalLB hands `.200` to Envoy; confirm with `kubectl -n envoy-gateway-system get svc`.
    - Re-run the tests against `192.168.75.200`.
    - Rollback: revert the commit and re-run `playbooks/tis_services/nginx.yml`.
5. **Clean up.** Set `legacyIngress.enabled: false` in both charts. Then delete:
   - `tis/templates/ingress.yaml`
   - `itspe-fast/templates/ing.yaml`
   - `nginx.yml`
   - `nginx-values.yaml`
   - `nginx_ip` in `group_vars/all.yml`
6. **Harden:**
   - Turn on TLS (`gateway.web.tls`), and either distribute the internal root CA or use Let's Encrypt.
   - Add rate limits (`gateway.web.rateLimit`).
   - Enable the device gateway with `allowedCIDRs`.
   - Close the legacy ports once clients use 443.

Envoy Gateway v1.10 is supported until 2027-05-05. Upgrade the CRDs before each minor upgrade, because Helm doesn't.

---

## 15. Operations quick reference

| Task | Command |
|---|---|
| ArgoCD app status | `kubectl -n argo get applications` |
| Pods and restarts | `kubectl get pods -o wide` |
| Pull a new `:sand` image | `kubectl rollout restart deploy/tis-api-grpc` (or the relevant workload) |
| App logs | `kubectl logs deploy/tis-api-grpc` or the files in `/itspe-logs` inside the pod |
| One tis-platform adapter's logs | `kubectl logs tis-platform-0 -c itspe-home-telemetry` |
| Gateway status | `kubectl get gateway,httproute,grpcroute,tcproute -A` |
| Envoy proxies | `kubectl -n envoy-gateway-system get pods,svc` |
| Autoscaler status | `kubectl get hpa` |
| RQ queues | Teleport app `rq-dashboard` |

### Troubleshooting

- **Terraform errors:** check that the Proxmox API is reachable and the token has the right permissions.
- **Ansible connection issues:** check SSH reachability and credentials for the VMs.
- **Pod in CrashLoopBackOff:** check `kubectl logs <pod>`, then whether MySQL, Redis and EMQX are reachable from the pod.
- **Pod stuck in Init:** it is waiting for `tis-api` (`/tis/docs`) or `tis-api-grpc`. Fix those first.
- **ArgoCD sync failing on Gateway resources:** the Gateway API CRDs are missing. Run `envoy-gateway.yml` before enabling `gateway.enabled`.

---

## 16. Production readiness roadmap

```mermaid
flowchart LR
    subgraph p0["P0: now, security and safety"]
        a1["Rotate committed secrets,<br/>move to External Secrets"]
        a2["Gateway cutover, close Redis<br/>and admin ports"]
        a3["MySQL + NAS backups,<br/>tested restore"]
        a4["Fix HPA requests, PDB<br/>mismatches, DB port"]
    end
    subgraph p1["P1: reliability"]
        b1["3rd Proxmox host,<br/>masters spread"]
        b2["MySQL replica + router"]
        b3["Redis Sentinel, rqlite x3"]
        b4["Alertmanager, Grafana,<br/>exporters"]
        b5["TLS, NetworkPolicies"]
    end
    subgraph p2["P2: process and scale"]
        c1["CI checks, immutable<br/>signed images"]
        c2["One chart + values per site,<br/>ApplicationSet"]
        c3["KEDA worker autoscaling"]
        c4["Split tis-platform,<br/>tracing, SLOs"]
    end
    p0 --> p1 --> p2
```

| Priority | Item | Section |
|---|---|---|
| P0 | Rotate every committed credential; move to External Secrets or Sealed Secrets | [12](#12-security) |
| P0 | Gateway cutover; remove the Redis and admin UI exposure | [7](#7-networking-and-traffic) |
| P0 | MySQL and NAS backups with a tested restore | [8](#8-storage), [9](#9-data-layer) |
| P0 | Fix the HPA memory requests, the PDB/replica mismatches and the tis-platform DB port | [6.1](#61-tis-chart-core-platform), [17](#17-known-issues) |
| P0 | Turn on rqlite persistence | [5](#5-shared-platform-services) |
| P1 | Third Proxmox host with the masters spread across hosts | [3](#3-infrastructure-layer-proxmox-and-terraform) |
| P1 | MySQL replica with a router; Redis Sentinel; rqlite x3 | [9](#9-data-layer), [5](#5-shared-platform-services) |
| P1 | Alertmanager, Grafana, exporters and alert rules | [11](#11-observability) |
| P1 | TLS at the gateway; NetworkPolicies; EMQX client auth | [7](#7-networking-and-traffic), [5](#5-shared-platform-services) |
| P1 | Rolling node maintenance; snap refresh window; datastore backups | [4](#4-cluster-layer-microk8s-and-ansible) |
| P2 | CI checks; immutable, signed, scanned images; Harbor | [10](#10-delivery-gitops-and-releases) |
| P2 | One chart with per-site values and an ArgoCD ApplicationSet; all apps in ArgoCD | [10](#10-delivery-gitops-and-releases) |
| P2 | KEDA autoscaling for workers; split tis-platform; tracing and SLOs | [6](#6-application-layer), [11](#11-observability) |

---

## 17. Known issues

Found while documenting this repository; not yet fixed.

| # | Issue | Where |
|---|---|---|
| 1 | The atms cluster's ArgoCD apps deploy `sand-office` / `tis`, not `atms-k8s/tis` | `atms-k8s/ansible-playbook/playbooks/tis_services/config/argo-deploy-tis.yaml:13-14` |
| 2 | tis-platform `[DATABASE]` hard-codes `db_port=3306`; everything else uses `common.mysql.port` (3308) | `tis/configs/tis-platform/config.ini:70` |
| 3 | The HPAs scale on memory utilization, but the memory requests are empty, so utilization cannot be computed | `tis/templates/hpa.yaml:21,53`, `tis/values.yaml` |
| 4 | `tis-api` has 1 replica but its PDB requires 2; the single-replica PDBs (tis-web, tis-platform, fast, predex) block node drains | `tis/templates/pdb.yaml:18`, `itspe-fast/templates/pdb.yaml`, `predex/templates/pdb.yaml` |
| 5 | Unused values: `tisApiWeb.min/maxReplicas`, `vasd.min/maxReplicas: 0` (vasd still runs 1 pod), `tisApiRQ.replicas: 2` (the Deployment runs 1) | `tis/values.yaml:60,111,170` |
| 6 | martin gets the font directory as a tile source (`--font` is commented out) | `tis/templates/deployments.yaml:753-754` |
| 7 | tis-web points OSRM at `192.168.75.200:5000`, where nothing listens | `tis/values.yaml:107` |
| 8 | RQ log PVC size `3` has no unit (3 bytes); log PVCs are RWO but shared by many Deployments | `tis/values.yaml:167,171`, `algo-v3`, `itspe-fast`, `predex` |
| 9 | rqlite persistence is disabled | `ansible-playbook/playbooks/tis_services/config/rqlite-values.yaml` |
| 10 | services-api ConfigMap references a missing `atcc.config.ini` | `tis/templates/configmaps/services-api.yaml:12-13` |
| 11 | vasd-receiver liveness probe has duplicate `failureThreshold` / `timeoutSeconds` keys | `tis/templates/deployments.yaml:359-360` |
| 12 | `nfs-static-sc` mount option typo `noloc`; `warn: false` breaks on ansible-core 2.14 and later | `ansible-playbook/playbooks/nfs.yml:118,27` |
| 13 | `script.sh` uses `.Values.servicesEndpoints`, which doesn't exist in the itspe-fast chart; predex reads `config.webApiWorkers` instead of `config.serverConf.webApiWorkers`, so it always uses the default | `itspe-fast/configs/itspe-fast/script.sh:15`, `predex/configs/predex/config.ini:93` |
| 14 | `restart-masters.yaml` restarts every master at once | `ansible-playbook/playbooks/restart-masters.yaml` |
| 15 | Committed credentials in configs, Terraform and Ansible (see section 12) | multiple |
