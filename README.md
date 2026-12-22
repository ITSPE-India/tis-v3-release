# TIS v3 Release: Architecture, Deployment and Production Guide

Deployment repository for **TIS v3**, ITSPE's traffic management platform (ATCS adaptive signal
control, ATMS, GPS and public transport tracking, VMS, detectors, enforcement), running on an
on-premises MicroK8s cluster on Proxmox.

This branch, `sand-office`, is the **office sandbox cluster**. It is deployed **by hand with Helm 4
from `sand-office-db1`** (as root, from `/home/sand-office-db1/tis-v3-release`). ArgoCD is not
installed on this cluster, so pushing to the branch does not deploy anything by itself.

> **Last verified against the live cluster:** 2026-12-22. Versions then: Kubernetes v1.34.9 (MicroK8s snap revision 9063, automatic updates held), containerd 1.7.29, Helm v4.3.3, `tis` release revision 54.
> Statements marked *today* describe what was running then, not what the playbooks could install.

## What changed in December 2026

Two rounds of work, both done in this repository and on the live cluster:

1. **2026-12-21, rollouts and releases:** faster restarts, correct scheduling, versioned images.
2. **2026-12-22, platform maintenance:** supported versions of the platform components, renewed control-plane certificates, and no more unattended MicroK8s updates.

```mermaid
flowchart LR
    subgraph d1["2026-12-21: rollouts and releases"]
        p1["Startup probes, preStop,<br/>50% surge"] --> r1["Full restart<br/>147 s to 67 s"]
        p2["Memory requests,<br/>Redis 9Gi"] --> r2["No more node<br/>overpacking"]
        p3["vX.Y.Z tags, tis-push,<br/>tis-release.py"] --> r3["Pull only on version change,<br/>one-command release, rollback"]
    end
    subgraph d2["2026-12-22: platform maintenance"]
        q1["Helm 4.3.3, csi-driver-nfs 4.13.6,<br/>KEDA 2.21.2, Alloy 1.17.0"] --> s1["Supported versions,<br/>KEDA CVE fixed"]
        q2["Control-plane certificates<br/>renewed on all masters"] --> s2["Metrics and autoscaling work<br/>through every master"]
        q3["MicroK8s updates held,<br/>upgrade runbook"] --> s3["No unattended runtime restarts,<br/>planned path to containerd 2"]
    end
```

### 2026-12-21: rollouts and releases

A full redeploy took 10–15 minutes, and even a restart with every image already on the nodes took
about 2.5 minutes. The investigation showed that Helm was never the bottleneck: `helm upgrade` renders and
applies everything in about 8 seconds. The time went into probe delays, image downloads and slow
shutdowns. The work also exposed a scheduling flaw that caused a node outage. All changes below are in this repository.

| Area | Change | Effect | Where |
|---|---|---|---|
| Rollout speed | Startup probes replace the fixed 60 s `initialDelaySeconds`. Shorter probe periods. gRPC Deployments roll with `maxSurge: 50%`, `maxUnavailable: 50%` | Restart of every workload with cached images: **147 s → 67 s** | `tis/templates/deployments.yaml` |
| Graceful shutdown | `preStop: sleep 10` on tis-api-grpc, tis-api and services-api-grpc. `terminationGracePeriodSeconds: 10` on tis-platform | Endpoints are removed before the process stops. tis-platform no longer waits 30 s for adapters that ignore SIGTERM | `deployments.yaml`, `tis-platform-deployment.yml` |
| Scheduling | A memory request on every `tis` container, sized from measured usage | The scheduler sees real memory use, so it can't overpack a node again (see the incident below) | `tis/values.yaml`, `_helpers.tpl` |
| Redis | Memory request 2000Mi → **9Gi**. Redis holds about 7.2 GiB | Nothing else is scheduled into the memory Redis needs | `ansible-playbook/playbooks/tis_services/config/redis-values.yaml` |
| Restart switch | `restartedAt` value, rendered as a pod annotation | `helm upgrade tis tis --set restartedAt=$(date +%s)` restarts everything. A plain `helm upgrade tis tis` restarts only what changed | `tis/values.yaml`, `_helpers.tpl` |
| Images | Immutable version tags (`vX.Y.Z`) instead of `:sand`. The pull policy follows the tag | An image is downloaded only when its version changes. Pods restart even when the registry is unreachable. Rollback works | [section 10](#10-delivery-releases-and-images) |
| Release tooling | `tis-push` on the build machine, `scripts/tis-release.py` on db1 | Releasing means pushing a new minor or patch version and running one command. Only the workloads using that image restart | [`scripts/`](scripts/README.md) |
| Build cache | `docker-cleanup` replaces `docker system prune -a`, and root's shell blocks the latter | Rebuilding with unchanged dependencies gives byte-identical layers (3 s). Nodes stop re-downloading about 200 MB per image on every release | `scripts/docker-cleanup` |
| Fixes | tis-platform `db_port` 3306 → `common.mysql.port` (3308). tis-api PDB 2 → 1. Init containers use `busybox:1.37` with `IfNotPresent`. Duplicate vasd probe keys removed | tis-platform no longer crash-loops on its database connection | `tis/configs/tis-platform/config.ini`, `tis/templates/` |

**Measured on the sand-office cluster:**

| Measurement | Before | After |
|---|---|---|
| `helm upgrade` itself (render and apply) | 8 s | 8 s |
| Restart of all workloads, images cached | 147 s (10 Deployments) | **67 s** (all 12, including both StatefulSets) |
| `helm upgrade --wait` for a full restart | n/a | about 99 s |
| New release: image download | about 2.4 GiB across 4 workers, about 5 min over the 68 Mbit/s office link | only the changed layers, once the build cache is kept |
| Re-tagging an unchanged image | n/a | 0.1–0.8 s per node (manifest only) |

**Incident, 2026-12-21 21:51 IST.**
- **Cause:** a restart-everything test packed sand-office-worker4 until it ran out of memory and hung. Pods without memory requests are invisible to the scheduler, and Redis requested 2 GiB while using 7.5 GiB. The node has no swap.
- **Impact:** Redis was down for about 33 minutes, and tis-api-grpc crash-looped until Redis came back.
- **Recovery:** VM 108 had to be **reset** in Proxmox, because the graceful "Reboot" hung.
- **Fix:** the memory requests above.
- **Rule from now on:** every pod needs a memory request close to its real use.

### 2026-12-22: platform maintenance

| Area | Change | Effect | Where |
|---|---|---|---|
| Helm client (db1) | v4.2.4 → **v4.3.3**, checksum-verified. The old binary is kept as `/usr/local/bin/helm-v4.2.4.bak` | Latest Helm 4 release. All 13 releases read correctly and a server-side dry run of `tis` passed | db1 |
| csi-driver-nfs | 4.13.4 → **4.13.6** (nfsplugin 4.13.6, csi-resizer 2.2.1) | Patch fixes. Running pods still read uploads and write logs. A new NFS volume was created, written and deleted | `playbooks/nfs.yml`, now pinned |
| KEDA | 2.18.1 → **2.21.2** | 2.18 predates Kubernetes 1.34. 2.21 supports 1.34–1.36 and fixes a critical CVE. Nothing uses KEDA yet, and its webhooks can't block anything (`failurePolicy: Ignore`) | `playbooks/tis_services/keda.yml`, pinned |
| Grafana Alloy | chart 1.4.0 → **1.17.0** (Alloy v1.11.3 → **v1.23.0**) | Identical log config. The config-reloader sidecar now runs non-root with a read-only filesystem. Loki receives the same volume as before (about 11.7k lines per 5 min) | `playbooks/tis_services/alloy.yaml`, pinned |
| Control-plane certificates | `front-proxy-client.crt` renewed on all 3 masters, `server.crt` on master3 | Metrics and KEDA calls work through every API server again, so autoscaling no longer depends on which master leads. Earliest expiry is now 2027-12-10 | [section 4](#control-plane-certificates) |
| MicroK8s updates | `snap refresh --hold microk8s` on all 8 nodes | Kubernetes and containerd no longer update themselves on every node at once, unattended | [section 4](#4-cluster-layer-microk8s-and-ansible) |
| Upgrade plan | Runbook for MicroK8s 1.34 → 1.35 → 1.36 | A planned route off containerd 1.7, which is past end of life, to containerd 2 | [`docs/microk8s-upgrade-plan.md`](docs/microk8s-upgrade-plan.md) |

**Found 2026-12-22: expired control-plane certificates.**
- **Cause:** MicroK8s issues each master's `front-proxy-client` certificate for one year. On master1 and master2 they expired on 2026-12-10, and nothing alerted.
- **Impact:** every call through those two API servers to an aggregated API failed. That covers metrics-server (`kubectl top` on db1 failed) and KEDA's metrics API. The HPAs kept working only because the controller-manager leader happened to be on master3; a leader change would have frozen all autoscaling.
- **How it was found:** KEDA 2.21 checks the certificate its caller presents, where 2.18 didn't, so the KEDA upgrade surfaced it.
- **Fix:** `microk8s refresh-certs -e front-proxy-client.crt`, one master at a time. Each API server was back in 5–18 s and no pod restarted. Verified after the controller-manager leadership moved to master1.
- **Prevention:** alerts on certificate expiry and on unavailable aggregated APIs ([section 11](#11-observability-logging-metrics-and-alerting)); renew all masters around November 2027.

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
10. [Delivery: releases and images](#10-delivery-releases-and-images)
11. [Observability: logging, metrics and alerting](#11-observability-logging-metrics-and-alerting)
12. [Security](#12-security)
13. [High availability and disaster recovery](#13-high-availability-and-disaster-recovery)
14. [Deployment guide](#14-deployment-guide)
15. [Operations quick reference](#15-operations-quick-reference)
16. [Production readiness roadmap](#16-production-readiness-roadmap)
17. [Known issues](#17-known-issues)

Every architecture section has two parts: **How it works today**, then **Production-ready
suggestions**, with a diagram of the target state where it helps.

---

## 1. Overview

### 1.1 Repository layout

| Path | What it is | How it is applied |
|---|---|---|
| `terraform/server-setup/` | Proxmox VMs for the sand-office cluster | `terraform apply` (manual); state is committed |
| `ansible-playbook/` | MicroK8s install and shared platform services | `ansible-playbook` (manual) |
| `tis/` | Core TIS Helm chart (APIs, receivers, platform adapters, GUI) | `helm upgrade tis tis` on db1, or `scripts/tis-release.py` for new image versions |
| `scripts/` | Release tooling: `tis-release.py` (db1), `tis-push.py` and `docker-cleanup` (build machine), a systemd timer (not enabled) | see [`scripts/README.md`](scripts/README.md) and [section 10](#10-delivery-releases-and-images) |
| `docs/` | Runbooks: [`microk8s-upgrade-plan.md`](docs/microk8s-upgrade-plan.md); k9s guide: [`k9s-commands.md`](docs/k9s-commands.md) | read before cluster upgrades; k9s for watching the cluster from db1 |
| `itspe-fast/` | FAST signal optimisation (SUMO based) | `helm upgrade --install itspe-fast ./itspe-fast` (manual) |
| `predex/` | Predex: SUMO simulation and incident prediction API | `helm upgrade --install` (manual) |
| `algo-v3/` | Algorithms v3: travel time and accident risk Celery workers | `helm upgrade --install` (manual); not installed on sand-office |
| `neptunev4/` | Neptune v4 fleet tracking (KSRTC TVM) | `helm upgrade --install` with gitignored `neptunev4/secrets.yaml`; release `neptune-app` is currently `failed` |
| `atms-k8s/` | Second cluster (ATMS): its own Terraform, Ansible and an older `tis` chart (v3.91) | manual |
| `.teleport/` | Teleport kube agent values (cluster `sand-office`) | `helm upgrade` (manual) |

### 1.2 Branches and environments

- Each remote branch is one site or deployment: `atcs-<city>`, `atms-*`, `pt-*`, `cepl`, `nayanam-release` and so on.
- `sand-office` is this cluster. Its working copy on `sand-office-db1` is what gets deployed, so commit and push from there. Every other copy of this branch (including the build machine's) can lag behind it.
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
            edge["Envoy Gateway<br/>Gateway tis-gateway, LB IP 192.168.75.200"]
            subgraph appsns["Namespace default: applications"]
                tis["tis chart<br/>APIs, receivers, platform, GUI"]
                fast["itspe-fast"]
                predex["predex (SUMO)"]
                neptune["neptunev4"]
            end
            subgraph platform["Shared platform services"]
                emqx["EMQX x3 (MQTT)"]
                redis["Redis"]
                rqlite["rqlite"]
                alloy["Grafana Alloy<br/>log shipping"]
                ms["metrics-server<br/>HPA only"]
            end
        end
    end

    subgraph office["Office LAN 192.168.75.0/24"]
        db1["sand-office-db1 .112<br/>MySQL :3308<br/>Helm deploys, tis-release"]
        nas[("TrueNAS NFS .111")]
    end

    subgraph dc["Datacenter 38.109.10.0/24"]
        build["Build machine .123<br/>docker build, tis-push"]
        registry["Registry .122:5000<br/>immutable vX.Y.Z tags"]
        lg["Loki 3.3 + Grafana 13<br/>.127"]
        teleport["Teleport proxy"]
    end

    browser --> edge
    extapps --> edge
    devices --> edge
    edge --> tis
    edge --> fast
    tis --> db1
    tis --> redis
    tis --> emqx
    fast --> db1
    predex --> db1
    appsns -.->|"volumes"| nas
    build -->|"push"| registry
    registry -.->|"pull once per version"| k8s
    db1 -.->|"helm upgrade"| k8s
    alloy -.->|"logs, plain HTTP"| lg
    teleport -.->|"kubectl, admin apps"| k8s
```

The system is built in layers, each with its own tool:

```mermaid
flowchart LR
    tf["1. Terraform<br/>terraform/server-setup"] -->|"VMs + cloud-init"| vms["Ubuntu 24.04 VMs"]
    vms --> ans["2. Ansible<br/>ansible-playbook/"]
    ans -->|"MicroK8s, NFS CSI, MetalLB,<br/>platform Helm releases"| cluster["MicroK8s cluster"]
    build["3. Build machine<br/>docker compose build, tis-push"] -->|"vX.Y.Z"| reg["Registry"]
    db1["4. db1 as root<br/>helm upgrade, scripts/tis-release.py"] -->|"tis, itspe-fast, predex, neptunev4"| cluster
    reg -->|"pulled once per version"| cluster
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
| sand-office-worker4 | sand2 (VM 108) | .117 | 8 / 12 GB / 100 GB | worker; the only node with room for Redis (9Gi request) |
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
    pve1 -.->|"nightly backups"| pbs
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
| `playbooks/private-registry-setup.yml` | Configures containerd for the plain-HTTP registry `38.109.10.122:5000` (`args/certs.d/<registry>/hosts.toml`), then restarts MicroK8s **on every node at once**. The nodes also trust `103.110.127.42:5000`, `docker.io` and `localhost:32000` |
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

**Runtime facts** (checked 2026-12-22):

| Item | Today |
|---|---|
| MicroK8s | v1.34.9, snap revision 9063, channel `1.34/stable` (`microk8s_version` in `group_vars/all.yml`). **Automatic updates held** on all 8 nodes |
| Container runtime | containerd **1.7.29**, bundled in the snap. Past upstream end of life (September 2026). It can only be upgraded by upgrading MicroK8s: 1.35 brings containerd 2.1 |
| Datastore | dqlite with 3 voters (master1–3), so it survives one master down |
| Add-ons | dns, ha-cluster, helm, hostpath-storage, metallb, metrics-server, rbac |
| Default StorageClass | `microk8s-hostpath`, node-local disk (see [section 8](#8-storage)) |
| cgroup | v2 on every node |
| Disk | worker2, worker3 and worker4 at 82–84% used. Kubelet starts deleting cached images at 85% |

#### Control-plane certificates

| Certificate (per master) | Used for | Expires |
|---|---|---|
| `ca.crt`, `front-proxy-ca.crt` | Signing the certificates below | 2035 |
| `server.crt` | The API server's own TLS | master1, master2: 2027-12-10. master3: 2027-12-21 |
| `front-proxy-client.crt` | The API server's identity when it calls aggregated APIs (metrics-server, KEDA) | all masters: 2027-12-21 (renewed 2026-12-22) |

Check with `sudo microk8s refresh-certs -c` on each master. Renew one master at a time with `sudo microk8s refresh-certs -e <certificate>`; see [section 15](#15-operations-quick-reference).

```mermaid
flowchart LR
    hpa["HPA controller<br/>controller-manager leader"] --> agg
    top["kubectl top, KEDA clients"] --> agg
    subgraph apis["Any of the 3 API servers"]
        agg["Aggregation layer"]
    end
    agg -->|"mTLS: front-proxy-client.crt,<br/>signed by front-proxy-ca"| ms["metrics-server<br/>metrics.k8s.io"]
    agg -->|"same certificate"| kd["KEDA metrics server<br/>external.metrics.k8s.io"]
    ms -.->|"expired certificate:<br/>401, ServiceUnavailable"| agg
```

Each API server presents its own copy of the certificate, so one expired copy breaks these APIs only through that master. That's why the HPAs kept working through master3 while master1 and master2 failed.

### Production-ready suggestions

1. **Do rolling maintenance, never all nodes at once.** `restart-masters.yaml` stops every master at the same time, which is a full control-plane outage. Use `serial: 1` with cordon, drain, restart and uncordon.
2. **Control snap auto-refresh.** Snaps update themselves inside a channel, which can restart Kubernetes on a node at any time. **Done 2026-12-22:** `snap refresh --hold microk8s` on all 8 nodes (`snap list microk8s` shows `held`). Upgrade deliberately, following the plan below.
3. **Back up the datastore** with `microk8s dbctl backup -o <file>` before every cluster change, and on a schedule. Copy the file off the node.
4. **Fix root causes instead of cron restarts.** The nightly Calico restart and the hourly k9s kill hide real problems. Monitor Calico and node memory instead.
5. **Make the worker join idempotent**, as the master join already is. Also remove `warn: false` from `nfs.yml`, because ansible-core 2.14 and later reject it.
6. **Requests, quotas and priorities.**
   - Every `tis` container now has a memory request. Do the same for the other charts and the platform services: Alloy has none, and EMQX and others should be checked.
   - Add a `LimitRange` (a default request) and a `ResourceQuota` per namespace, so a pod without requests can't be scheduled unnoticed.
   - Add `PriorityClass`es, so Redis, EMQX, tis-api-grpc and tis-platform are the last to be evicted.
   - Consider a small swap or kubelet eviction thresholds on the workers, so memory pressure evicts pods instead of hanging the node. That is what happened to worker4 on 2026-12-21.
7. **Registry.** Replace the plain-HTTP registry with Harbor or another registry with TLS, auth and tag immutability. Mirror the Docker Hub images too: nginx, martin and rq-dashboard are still pulled from Docker Hub with moving tags (busybox is pinned to 1.37).
8. **Upgrades.** Move one minor version at a time, rehearsed on a non-production cluster first. MicroK8s bundles containerd, so containerd is upgraded only by upgrading MicroK8s (1.34 has containerd 1.7, which is past end of life; 1.35 brings containerd 2.1). Step-by-step runbook: [`docs/microk8s-upgrade-plan.md`](docs/microk8s-upgrade-plan.md).
9. **Alert on certificate expiry** 30 days ahead, and on unavailable aggregated APIs ([section 11](#11-observability-logging-metrics-and-alerting)). The expired certificates found on 2026-12-22 had gone unnoticed for 12 days.
10. **Free disk on worker2–4** (82–84% used) before kubelet's image cleanup at 85% starts deleting cached images, which would make the next restart download them again.

Upgrade order from the runbook. Masters go first, because a kubelet must never be newer than the API servers. worker4 goes last, because draining it takes Redis down:

```mermaid
flowchart LR
    pre["Pre-flight<br/>health checks, dqlite backup,<br/>Helm values, MySQL backup"] --> m1
    subgraph masters["Masters, one at a time"]
        m1["master1<br/>check API server feature gates"] --> m2["master2"]
        m2 --> m3["master3"]
    end
    m3 --> w2["worker2 canary<br/>forced image pull test"]
    w2 --> w1["worker1"]
    w1 --> w3["worker3<br/>tis-api, tis-web, tis-platform restart"]
    w3 --> sumo["sumo-server<br/>predex down"]
    sumo --> w4["worker4 last<br/>Redis down 10-15 min"]
    w4 --> post["Verify cluster,<br/>re-check snap hold"]
```

Each node in that order goes through the same loop:

```mermaid
flowchart LR
    drain["kubectl drain<br/>fallback --disable-eviction<br/>for 0-disruption PDBs"] --> refresh["snap refresh microk8s<br/>--channel=1.35/stable"]
    refresh --> ready{"Node Ready,<br/>new version?"}
    ready -->|"yes"| uncordon["kubectl uncordon,<br/>check pods on the node"]
    uncordon --> next["Next node"]
    ready -->|"no"| revert["snap revert microk8s,<br/>investigate"]
```

---

## 5. Shared platform services

### How it works today

The playbooks are in `ansible-playbook/playbooks/tis_services/`, and their values are in `config/`.
A playbook existing doesn't mean the service is installed; the **Today** column shows what was running.

| Service | Namespace | Playbook | Today (chart / app) | Purpose | Notes |
|---|---|---|---|---|---|
| Envoy Gateway | envoy-gateway-system | `envoy-gateway.yml` | release `eg`, v1.10.1 | Gateway API edge on `.200` | 2 proxy replicas with a PDB. See [section 7](#7-networking-and-traffic) |
| ingress-nginx | n/a | `nginx.yml` | **removed** | Old edge | Uninstalled at the gateway cutover. The empty `ingress-nginx` namespace is left over |
| cert-manager | n/a | `cert-manager.yml` | **not installed** | TLS certificates | Needed before the gateway can serve 443 |
| EMQX | emqx | `emqx.yml` | 5.8.9 | MQTT broker, 3 replicas | Default dashboard login; no client authentication; chart version unpinned in the playbook |
| Redis | redis | `redis.yml` | Bitnami 20.11.4 / Redis 7.4.2 | Cache, pub/sub, RQ and Celery broker | Standalone, auth off, image `itspe/redis-cluster-json:latest`. Holds about 7.2 GiB (585k keys, only 22k with a TTL), memory request **9Gi**, so it only fits on worker4 |
| rqlite | rqlite | `rqlite.yml` | 1.15.1 / 8.36.11 | Distributed SQLite used by tis-api | 1 replica, **persistence disabled** |
| Grafana Alloy | alloy | `alloy.yaml` | 1.17.0 / v1.23.0 | Ships selected pods' logs to Loki at `38.109.10.127` | DaemonSet on 5 nodes, clustering off. See [section 11](#11-observability-logging-metrics-and-alerting) |
| metrics-server | kube-system | MicroK8s addon | running | Resource metrics for HPAs and `kubectl top` | The only metrics source in the cluster. Unreachable through master1 and master2 until their certificates were renewed on 2026-12-22 |
| Prometheus | n/a | `prometheus.yaml` | **not installed** | Metrics, alerting | No metrics or alerting stack runs today |
| KEDA | keda | `keda.yml` | 2.21.2 | Event-driven autoscaling | Installed, not used yet. Supports Kubernetes 1.34–1.36 |
| ArgoCD | n/a | `argocd.yaml` | **not installed** | GitOps | No `applications.argoproj.io` CRD on the cluster |
| rq-dashboard | rq-dashboard | `rq-dashboard.yml` | namespace only | RQ queue UI | No Deployment running |
| Portainer | portainer | `config/portainer.yaml` | 239.1.0 / 2.39.1 | Cluster UI | Data on worker4's local disk (`microk8s-hostpath`), so it can only run there |
| Teleport agent | teleport-agent | `.teleport/prod-cluster-values.yaml` | 18.11.18 | Remote kubectl and app access | Same version as the Teleport server. Upgrade the server before the agent |
| csi-driver-nfs | kube-system | `nfs.yml` | 4.13.6 | NFS volumes | Chart version pinned in the playbook |
| MetalLB | metallb-system | MicroK8s addon | running | LoadBalancer IPs | |

```mermaid
flowchart LR
    subgraph appsx["Applications"]
        tisapps["tis services"]
        celeryapps["fast, predex"]
        rqw["RQ workers"]
    end
    subgraph emqxns["emqx"]
        emqx["EMQX x3"]
    end
    subgraph redisns["redis"]
        redis[("Redis standalone<br/>~7.2 GiB, request 9Gi")]
    end
    subgraph rqlitens["rqlite"]
        rql[("rqlite x1, no persistence")]
    end
    subgraph alloyns["alloy"]
        alloy["Alloy DaemonSet x5"]
    end
    tisapps --> emqx
    tisapps --> redis
    tisapps --> rql
    celeryapps --> redis
    rqw --> redis
    alloy -.->|"tail logs of listed pods<br/>through the API server"| appsx
    alloy --> loki["Loki, external .127"]
```

### Production-ready suggestions

1. **Redis.**
   - **Stop the growth.** Only 22k of its 585k keys expire, so Redis grows until it no longer fits on worker4. Give cache keys a TTL. Set `maxmemory` with an eviction policy for the cache role. Alert at 85% of the request.
   - Turn on auth (password or ACLs).
   - Split the queue/broker Redis (persistent, `noeviction`) from the cache Redis (`allkeys-lru`).
   - Run replicas with Sentinel (or Valkey).
   - Pin the image tag instead of `latest`.
2. **EMQX.**
   - Change the default dashboard login.
   - Add client authentication for devices (username/password, JWT or X.509) and per-topic ACLs.
   - Use real certificates on 8883.
   - Pin the chart version.
3. **rqlite.** Turn on persistence and run 3 replicas for quorum. Today its data is lost on every pod restart.
4. **Observability.** Install a metrics and alerting stack and fix the log pipeline, as described in [section 11](#11-observability-logging-metrics-and-alerting).
5. **Pin every chart version.** csi-driver-nfs, KEDA and Alloy are now pinned. EMQX is still unpinned, so a re-run can upgrade it silently. Redis (Bitnami chart 20.11.4) is 8 major versions behind: don't upgrade it in place; plan a move off the Bitnami chart.
6. **Manage platform services from Git.** If ArgoCD is adopted, use app-of-apps, so Ansible only bootstraps the cluster.
7. **Use KEDA.** Scale RQ and Celery workers on queue length (the KEDA Redis list scaler) instead of fixed replica counts.
8. **Clean up leftovers:** the empty `ingress-nginx` and `rq-dashboard` namespaces.

```mermaid
flowchart TB
    gitp["Git: platform folder"] --> deploy["GitOps controller or Ansible"]
    deploy --> eg["Envoy Gateway"]
    deploy --> cm["cert-manager"]
    deploy --> emqx["EMQX x3<br/>client auth, topic ACLs, TLS"]
    deploy --> qredis["Queue Redis<br/>AOF, noeviction, auth"]
    deploy --> credis["Cache Redis<br/>maxmemory + LRU, auth"]
    deploy --> rq3["rqlite x3, persistent"]
    deploy --> obs["k8s-monitoring: Alloy,<br/>kube-state-metrics, node-exporter"]
    deploy --> keda["KEDA"]
    keda -->|"scale on queue length"| workers["RQ and Celery workers"]
    workers --> qredis
```

---

## 6. Application layer

All application charts deploy into namespace `default`. The `tis` chart must be installed first,
because it creates two things the other charts reuse:

- the shared `uploads` volume
- the `itspe-logger-config` ConfigMap

### 6.1 `tis` chart (core platform)

#### How it works today

| Component | Kind | Image / command | Port | Memory request (measured use) | Role |
|---|---|---|---|---|---|
| tis-api-grpc | Deployment, HPA 4-8 (memory 90%), PDB 2 | `tis-api:v3.95.1` / `tis-api-grpc` | 50051 | 512Mi (410–620Mi) | Main gRPC backend: MySQL, Redis, MQTT |
| tis-api | Deployment, 1 replica, PDB 1 | same image / `tis-api-web` | 7000 | 1000Mi (~920Mi) | REST API (`/tis/docs`), calls tis-api-grpc |
| services-api-grpc | Deployment, HPA 4-8 (memory 90%) | `services-api:v3.95.1` | 50055 | 128Mi (~100Mi) | Receivers and adapters: GPS, SPD, ATCS faults, SSM, ANPR, SRM signal priority |
| vasd-receiver | Deployment | services-api image / `itspe-home-spd-receiver` | 1212 | 64Mi (~40Mi) | Speed detector (VASD) HTTP receiver |
| tis-platform | StatefulSet, 1 pod, 7 containers | `platform-algo-container:v3.95.1` | 65432 (GPS) | 64Mi each, nms-adapter 192Mi (~410Mi in total) | See the list below |
| tis-web | StatefulSet, 1 pod | `tis-hhvm:v3.95.1` | 80 | 128Mi (~110Mi) | HHVM operator GUI |
| tis-platform-rq-worker | Deployment x2 | platform image / `rq worker-pool` | n/a | 128Mi (~100Mi) | Queues `ATCS_ControlSchedule`, `ATCS_JunctionSchedule`, `ATCS_ControlInstruction` |
| tis-api-rq-worker | Deployment x1 | tis-api image / `rq worker-pool` | n/a | 128Mi (~50Mi) | Queue `ATCS` |
| gps-listner | Deployment | `tis-gps-listener:v2.111.0` | 65432 | 256Mi | GPS TCP intake, forwards to services-api (optional ETA service) |
| osrm | Deployment | `osrm-backend:latest` | 5000 | 2Gi (~1.6Gi) | Routing (MLD), map data from `uploads/osrm-data` |
| martin-tileserver | Deployment | `maplibre/martin:latest` | 3000 (NodePort 30300) | 512Mi | Vector map tiles (`india.mbtiles`) |
| junction-proxy | Deployment | `nginx:stable-alpine` (stream) | 5101-5105 | 500Mi (limit) | TCP proxy to junction controllers J001-J005 (`192.168.75.214-219:5054`) for SVP signal priority |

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
    mysql[("MySQL :3308")]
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
    plat --> mysql
    rqp --> redis
    rqa --> redis
    svc -->|"SRM signal priority"| jp
    jp -->|"TCP 5054"| otu
    web -.->|"browser"| osrm
    web -.->|"browser"| martin
```

**Startup order** is enforced by init containers (`busybox:1.37`, `IfNotPresent`) that wait for their dependencies:

```mermaid
flowchart LR
    grpc["tis-api-grpc"] -->|"init: nc -z :50051"| api["tis-api"]
    api -->|"init: wget /tis/docs"| svc["services-api-grpc"]
    api --> vr["vasd-receiver"]
    api --> plat["tis-platform"]
    api --> rq["RQ workers"]
    api --> fast["itspe-fast pods"]
    api --> predex["predex pods"]
```

**How configuration reaches the pods:**

```mermaid
flowchart LR
    values["values.yaml<br/>common.mysql, redis, mqtt,<br/>serviceEndpoints, images"] -->|"tpl"| ini["configs/SERVICE/*.ini"]
    ini --> cms["ConfigMaps<br/>tis-api-config, services-api-config, ..."]
    cms -->|"subPath mount"| podcfg["/itspe-configs/config.ini<br/>in each container"]
    cms -->|"sha256 checksum annotation"| roll["Pod template changes,<br/>rolling restart"]
    tok["restartedAt value"] -->|"tis/restarted-at annotation"| roll
    tag["image tag in values.yaml"] --> roll
```

A pod restarts when one of three things changes:
- its configuration (through the checksum annotation)
- its image tag
- the `restartedAt` value

Anything else that is unchanged leaves the pods alone. `helm upgrade` applies all of this.

#### Rollout, probes and shutdown

Every long-running workload has a **startup probe**, so a new pod is checked every few seconds as
soon as it starts, instead of after a fixed delay. Readiness and liveness probes take over once
the startup probe has passed.

| Workload | Startup probe | Readiness | Liveness | Rollout and shutdown |
|---|---|---|---|---|
| tis-api-grpc | exec `health-check.py` (a real gRPC call) every 5 s, up to 5 min | every 10 s | every 60 s, 2 failures | `maxSurge 50%`, `maxUnavailable 50%`, `preStop: sleep 10` |
| services-api-grpc | exec, same pattern | every 10 s | every 60 s | `maxSurge 50%`, `maxUnavailable 50%`, `preStop: sleep 10` |
| tis-api | HTTP `/tis/docs` every 3 s, up to 5 min | every 10 s | every 60 s | `preStop: sleep 10` |
| vasd-receiver | exec curl every 3 s | every 15 s | every 15 s, 3 failures | default |
| tis-web | HTTP every 3 s | every 10 s | every 60 s | StatefulSet rolling update |
| osrm | TCP every 5 s, up to 5 min | every 10 s | every 30 s | default |
| martin-tileserver | TCP every 2 s, up to 3 min | every 10 s | every 30 s | default |
| tis-platform | none | none | none | `terminationGracePeriodSeconds: 10` |

```mermaid
sequenceDiagram
    participant H as helm upgrade
    participant D as Deployment controller
    participant N as New pod
    participant E as Service endpoints and Envoy
    participant O as Old pod
    H->>D: new pod template (image, config checksum or restartedAt)
    D->>N: create up to maxSurge new pods
    loop every 3-5 s until the app answers
        N->>N: startupProbe
    end
    N->>E: readinessProbe passes, pod added to endpoints
    D->>O: delete up to maxUnavailable old pods
    O->>E: pod removed from endpoints
    O->>O: preStop sleep 10 s, still serving in-flight requests
    O->>O: SIGTERM, then SIGKILL when the grace period ends
```

The slowest step is services-api-grpc, whose application needs 13–50 s to start. It rolls in two
batches of two pods.

#### Production-ready suggestions

1. **Switch the HPAs from memory to CPU.**
   - tis-api-grpc and services-api-grpc scale on memory at 90% of the request. Now that the requests match real usage, they sit at about 80%.
   - Python workers don't give memory back when load drops, so a memory-based HPA only ever scales up.
   - `tis/templates/hpa.yaml` already contains a commented-out CPU target. Use it, with a CPU request set.
2. **Make replicas and PDBs consistent.** `tis-api`, `tis-web` and `tis-platform` are single pods whose PDBs allow 0 disruptions, so they block every node drain. Run 2 replicas where the app allows it, or use `maxUnavailable: 1` for singletons.
3. **Retry instead of exiting on UNAVAILABLE.** During a tis-api-grpc rollout, vasd-receiver and the junction scheduler exit on their first refused gRPC call. They recover within 30 s, but should retry with backoff (gRPC `wait_for_ready` or a retry policy).
4. **Use the standard gRPC health protocol** (`grpc.health.v1`) and native `grpc:` probes instead of exec probes that start a Python interpreter each time. The RQ workers have no probes at all.
5. **Split `tis-platform` into one Deployment per adapter**, so each can be rolled out, scaled and monitored on its own. Keep singletons (the scheduler) at 1 replica, or add leader election.
6. **Move secrets out of the `configs/*.ini` files** into Kubernetes Secrets (see [section 12](#12-security)).
7. **Pod security.** Use `runAsNonRoot`, drop Linux capabilities, and make the root filesystem read-only where the app allows.
8. **Remove site-specific values from templates.** The junction IPs, the NFS server and the health-check credentials belong in values.

```mermaid
flowchart TB
    gw["Envoy Gateway"] --> api["tis-api x2<br/>HPA 2-4, PDB maxUnavailable 1"]
    gw --> grpc["tis-api-grpc<br/>HPA 4-8 on CPU"]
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
    grpc --> health["grpc.health.v1 probes,<br/>client retries with backoff"]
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

1. **Give these charts the same release discipline as `tis`:** versioned images, memory requests sized from measured use, and startup probes. Deploy every chart the same way (a release script now, GitOps later) instead of ad-hoc `helm upgrade --install`.
2. **Fix the shared log volumes.** One `ReadWriteOnce` log volume is mounted by many Deployments: 9 for algo-v3, 4 for fast, 3 for predex. It only works because NFS doesn't enforce RWO. Log to stdout instead, or use one volume per workload.
3. **Fix the single-replica PDBs.** A PDB with `minAvailable: 1` on a 1-replica Deployment blocks every node drain. Use `maxUnavailable: 1` for singletons.
4. **Autoscale Celery workers with KEDA** on queue length. predex-worker requests 10 GiB of memory per replica, so scale it to zero when idle.
5. **algo-v3 cleanup.** Pull from the same registry as everything else, and run memcache in the cluster instead of on the external host.

```mermaid
flowchart LR
    argo["Release script or GitOps"] --> fastx["itspe-fast"]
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
3. **Add probes, resources and a PDB**, and fix the failed `neptune-app` release (`helm history neptune-app` shows why). Keep secrets in External Secrets rather than a local file.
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

The cutover from ingress-nginx to the **Gateway API on Envoy Gateway** is done (commit `26f4a7c`).
- **Gateway:** `tis-gateway` (class `eg`, namespace `default`) owns the LAN IP `192.168.75.200` through MetalLB.
- **Proxies:** 2 Envoy proxy replicas with a PDB in `envoy-gateway-system`.
- **ingress-nginx:** uninstalled, and `legacyIngress.enabled` is `false`.

| Listener | Port | Route | Backend |
|---|---|---|---|
| `http` | 80 | HTTPRoute | `/gui`, `/models`, `/uploads` → tis-web:80. `/evaluation_api` → fast-api:8000 |
| `legacy-tis-api` | 7000 | HTTPRoute | tis-api:7000 |
| `legacy-tis-web` | 8888 | HTTPRoute | tis-web:80 |
| `legacy-vasd` | 1212 | HTTPRoute | vasd-receiver:1212 |
| `legacy-fast-api` | 8000 | HTTPRoute | fast-api:8000 |
| `legacy-tis-api-grpc` | 50051 | GRPCRoute | tis-api-grpc, each RPC balanced across all pods |
| `legacy-services-api-grpc` | 50055 | GRPCRoute | services-api-grpc, each RPC balanced across all pods |
| `legacy-mqtt`, `-tls`, `-ws`, `-wss` | 1883, 8883, 8083, 8084 | TCPRoute | EMQX |
| `legacy-gps` | 65432 | TCPRoute | tis-platform GPS |
| `legacy-osrm` | 5000 | TCPRoute | osrm |

- **Policies:** a `ClientTrafficPolicy` on the gateway, `BackendTrafficPolicy` objects for the two gRPC services, and an `EnvoyProxy` resource for the proxy deployment.
- **No longer on the LAN:** Redis 6379 and the admin UIs (8080, 9000, 9181). Admin access goes through Teleport.
- **Still exposed as NodePorts:** martin (30300) and neptunev4 (30000, 30080, 31433, 31434).
- **Not configured yet:** TLS (no Certificate, cert-manager isn't installed), authentication and rate limits (no `SecurityPolicy`), and the separate device gateway (`gateway.device.enabled: false`).
- **Inside the cluster:** services find each other through Kubernetes DNS (`tis-api-grpc:50051`, `emqx.emqx.svc.cluster.local`, and so on).

```mermaid
flowchart LR
    lan["LAN clients and devices"] --> lb["MetalLB 192.168.75.200"]
    lb --> envoy["Envoy proxies x2<br/>Gateway tis-gateway"]
    envoy -->|"HTTP :80 /gui /uploads /models, :8888"| web["tis-web"]
    envoy -->|"HTTP :80 /evaluation_api, :8000"| fast["fast-api"]
    envoy -->|"HTTP :7000"| api["tis-api"]
    envoy -->|"HTTP :1212"| vasd["vasd-receiver"]
    envoy -->|"gRPC :50051, per-RPC balancing"| grpc["tis-api-grpc pods"]
    envoy -->|"gRPC :50055, per-RPC balancing"| svc["services-api-grpc pods"]
    envoy -->|"TCP 1883 8883 8083 8084"| emqx["EMQX"]
    envoy -->|"TCP 65432"| gps["tis-platform GPS"]
    envoy -->|"TCP 5000"| osrm["osrm"]
    lan -->|"NodePorts 30300 30000 30080 31433 31434"| np["martin, neptunev4"]
    admins["Admins"] -->|"Teleport"| adm["kubectl, Portainer"]
```

### Production-ready suggestions

1. **TLS on 443.** Install cert-manager. Issue certificates from the internal CA, or from Let's Encrypt for public names. Redirect HTTP to HTTPS.
2. **Close the legacy ports** once clients use hostnames on 443.
3. **Authentication and rate limits at the edge.** Use an Envoy Gateway `SecurityPolicy` (API keys, JWT or OIDC) instead of one shared licence string. Add rate limits on login, OTP and SMS endpoints (`gateway.web.rateLimit`).
4. **A separate device gateway.** Give field devices their own IP and VLAN with a CIDR allowlist (`gateway.device`), so a device flood cannot starve the GUI and APIs.
5. **Move the NodePorts behind the gateway**: martin and the neptunev4 frontend and API as HTTPRoutes, the trackers as TCPRoutes.
6. **Access logs and metrics from Envoy.** These give per-route status, latency and client IP (see [section 11](#11-observability-logging-metrics-and-alerting)).
7. **NetworkPolicies.** Calico, the MicroK8s default network plugin, enforces them. Deny by default in each namespace, and allow only the paths the apps need:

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
    other["anything else"] -.->|"deny by default"| r
```

Target edge:

```mermaid
flowchart LR
    users["Browsers, API clients"] -->|"HTTPS 443"| webip["192.168.75.200"]
    devs["Field devices, own VLAN"] --> devip["Device gateway IP"]
    admins["Admins, SSO + MFA"] --> tp["Teleport"]
    subgraph eg["Envoy Gateway, 2+ replicas each"]
        wgw["tis-gateway<br/>TLS, SecurityPolicy, rate limits"]
        dgw["device-gateway<br/>1883/8883 + CIDR allowlist"]
    end
    webip --> wgw
    devip --> dgw
    wgw -->|"HTTPRoute"| httpsvc["tis-web, tis-api, fast-api, vasd, martin, neptune"]
    wgw -->|"GRPCRoute"| grpcsvc["tis-api-grpc, services-api-grpc"]
    dgw -->|"TCPRoute"| emqx["EMQX"]
    tp --> admin["kubectl, Portainer, rq-dashboard"]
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
  - Redis and EMQX data (and Prometheus data, once a metrics stack is installed). The live Redis data is a 12 GiB NFS volume, so Redis isn't tied to a node's disk
- **Node-local disk:** `microk8s-hostpath` is the cluster's **default** StorageClass. Any PVC without a `storageClassName` lands on one node's disk and ties its pod to that node. Today that's Portainer (worker4), plus seven orphaned PVCs from an earlier install (2026-07-02) that no pod uses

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
    infra["Redis, EMQX data"] --> sc
    appsall["tis, fast, predex, algo-v3 pods"] --> pvcup
    osrm["osrm, read-only osrm-data"] --> pvcup
    subgraph local["Node-local disk"]
        hp["StorageClass microk8s-hostpath<br/>cluster default"]
    end
    portainer["Portainer data,<br/>worker4 only"] --> hp
    orphans["7 orphaned PVCs<br/>from July 2026"] -.-> hp
```

### Production-ready suggestions

1. **Backups.**
   - Take hourly ZFS snapshots on TrueNAS and replicate them offsite.
   - Back up Kubernetes objects and volume data with Velero.
   - Test restores regularly.
2. **Protect data from GitOps deletes.**
   - The data PVCs use `nfs-dynamic-sc` with reclaim policy **Delete**, so `helm uninstall` or a template removed from the chart deletes their data. Add `helm.sh/resource-policy: keep` to the data PVCs. If GitOps is adopted later, also add `argocd.argoproj.io/sync-options: Prune=false,Delete=false`.
   - Use a Retain StorageClass for anything that must survive.
3. **Logs to stdout, not files on NFS.** This gives one log pipeline (Alloy to Loki), removes the NFS write load, and fixes the shared-RWO problem. Today the log folders also collect `.nfs*` files, which NFS leaves behind when a log file is deleted while a process still has it open (see [section 11](#11-observability-logging-metrics-and-alerting)).
4. **Make storage highly available.** A single NAS is a single point of failure for uploads, Redis and every log. Use TrueNAS HA or a replicated standby.
5. **Stop new data landing on node-local disk.** Make `nfs-dynamic-sc` the default StorageClass (or remove the default flag from `microk8s-hostpath`), move Portainer to NFS, and delete the orphaned PVCs after checking them.
6. **Fix the sizes and add capacity alerts.**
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

- **MySQL** runs outside the cluster on `192.168.75.112` (`sand-office-db1`, which is also the deploy host). Port 3308 serves this environment; the other ports on that host serve other sites. Every chart takes the port from `common.mysql.port`; tis-platform hard-coded 3306 until December 2026.
  - Databases: `htms`, `htms_audit`, `htms_archive`, `ecb`, `policing`, `transit`, `transit_audit`, `htms_tvm`.
  - All services connect as `root`.
- **Redis** handles cache, pub/sub topics, the RQ queues (`ATCS*`) and the Celery broker for fast, predex and algo-v3. It holds about 7.2 GiB in 585k keys, and only about 22k keys have a TTL, so it keeps growing. Its memory request is 9Gi, which only fits on worker4.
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
5. **Split Redis by role and stop the growth.** A persistent, authenticated Redis for queues (`noeviction`). A separate Redis for cache, with TTLs on its keys and `maxmemory` plus an LRU eviction policy. Sentinel for failover.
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

## 10. Delivery: releases and images

### How it works today

Images are built on the build machine (`38.109.10.123`, in `/home/ubuntu/tis-v2-release`) and
pushed to the registry `38.109.10.122:5000`. That registry is also reachable as
`release.itspe.co.in:8080`.

**Every push gets its own version tag** (`vMAJOR.MINOR.PATCH`), and a tag is never overwritten. That
gives the cluster an exact signal for "this image is new".

The chart takes its pull policy from the tag:
- **A version tag** gets `IfNotPresent`. A node downloads it once and never checks the registry again for that tag, so pods restart even when the registry is unreachable.
- **A moving tag** (`sand`, `latest`) keeps `Always`. That applies to osrm and martin today.

```mermaid
flowchart LR
    subgraph build["Build machine 38.109.10.123"]
        src["Source repos<br/>tis-v2-release"] --> bld["docker compose build<br/>BuildKit cache kept"]
        bld --> push["tis-push IMAGE<br/>next patch, --minor, --major"]
    end
    push -->|"vX.Y.Z, never overwritten"| reg["Registry 38.109.10.122:5000"]
    subgraph db1["sand-office-db1, as root"]
        rel["scripts/tis-release.py"] -->|"writes the new tags"| vals["tis/values.yaml"]
        vals --> helm["helm upgrade --wait<br/>--rollback-on-failure"]
    end
    reg -->|"tag list"| rel
    helm --> cluster["Cluster: only workloads<br/>whose image changed restart"]
    reg -->|"pulled once per version"| cluster
```

**A release, step by step:**

```mermaid
sequenceDiagram
    actor Dev as Developer
    participant B as Build machine
    participant R as Registry
    actor Ops as Operator on db1
    participant T as tis-release.py
    participant H as Helm 4
    participant K as Cluster
    Dev->>B: docker compose -f docker-compose.linux.yml build tis-api
    B->>R: tis-push tis-api, v3.95.1 becomes v3.95.2
    Ops->>T: scripts/tis-release.py --check
    T->>R: list tags, find the newest minor or patch in the same major
    T-->>Ops: tisApiGrpc v3.95.1 to v3.95.2
    Ops->>T: scripts/tis-release.py
    T->>T: write the tag into tis/values.yaml
    T->>H: helm upgrade tis tis --wait --rollback-on-failure
    H->>K: new pod template for tis-api-grpc, tis-api, tis-api-rq-worker
    K->>R: pull v3.95.2, once per node
    alt all pods ready within 10 minutes
        H-->>T: deployed
    else rollout fails
        H->>K: roll back to the previous revision
        T->>T: restore tis/values.yaml
    end
```

| Image | Compose service | Key in `tis/values.yaml` | Workloads restarted when it changes |
|---|---|---|---|
| `tis-api` | `tis-api` | `services.tisApiGrpc` | tis-api-grpc, tis-api, tis-api-rq-worker |
| `services-api` | `services-api` | `services.servicesApi` | services-api-grpc, vasd-receiver |
| `platform-algo-container` | `platform-background` | `services.tisPlatform` | tis-platform, tis-platform-rq-worker |
| `tis-hhvm` | `hhvm` | `services.tisWeb` | tis-web |
| `tis-gps-listener` | n/a | `services.tisGpsListener` | gps-listner |
| `osrm-backend:latest`, `maplibre/martin:latest` | n/a | n/a | not versioned yet (`Always`) |

**Versioning rules**

| Situation | What happens |
|---|---|
| `tis-push IMAGE` | Next patch: v3.95.1 → v3.95.2 |
| `tis-push IMAGE --minor` / `--major` / `--version X.Y.Z` | v3.96.0 / v4.0.0 / exactly that version (must be higher than the current highest) |
| `tis-push IMAGE --promote sand` | Gives an image already in the registry a version tag, without pulling or rebuilding |
| Pushing a tag that already exists | Refused |
| New minor or patch in the registry | `tis-release.py` releases it |
| New major in the registry | Reported, never released unless you pass `--allow-major` |
| `autoRelease: false` under a service | The service is held on its current version |

**Commands**

```bash
# Build machine
cd /home/ubuntu/tis-v2-release
docker compose -f docker-compose.linux.yml build tis-api
tis-push tis-api                       # or --minor, --major, --dry-run, --list

# db1, as root
cd /home/sand-office-db1/tis-v3-release
python3 scripts/tis-release.py --check  # what would be released
python3 scripts/tis-release.py          # release it; logs to /var/log/tis-release.log

helm upgrade tis tis                                       # apply chart or config changes; restarts only what changed
helm upgrade tis tis --set restartedAt=$(date +%s) --wait  # restart everything, same versions, no downloads
helm history tis && helm rollback tis <revision>           # roll back
```

After a rollback, put the old tag in `values.yaml` and set `autoRelease: false` for that service.
Otherwise the next `tis-release.py` run releases the newest version again.

**Build cache.**
- **Why it matters:** the Dockerfiles install dependencies in their own stage and copy them into the image with `COPY --link`. If the BuildKit cache is kept, a rebuild with unchanged dependencies produces byte-identical layers. Measured: 3 s, all 12 layers identical. Nodes then download only the small application layers of a new release.
- **What used to happen:** `docker system prune -a` deleted the cache. Every build then re-created the ~200 MB dependency layer with a new digest, and every node downloaded it again: about 5 minutes per release over the office link.
- **Now:** use `docker-cleanup` instead. It removes old containers, images and cache entries but keeps recent cache. Root's shell blocks `docker system prune`. BuildKit also trims its own cache: it keeps 27 GiB of disk free and drops entries unused for 60 days.

**Helm 4 behaviour to know**
- **Server-side apply:** Helm 4 uses server-side apply. An empty value such as `limits.memory:` is sent as `0`, and the API server then rejects any memory request. Templates omit empty values with `{{- with }}`.
- **Validating a render:** `helm upgrade --dry-run=server` did not catch that error. Validate with `kubectl apply --server-side --dry-run=server --field-manager=helm -f <rendered.yaml>`.
- **Reused values:** a plain `helm upgrade tis tis` (no `-f`, no `--set`) reuses the values given at the previous upgrade. Those come back as JSON, so a number such as `restartedAt` becomes a float. The `tis.restartAnnotation` helper prints integers and floats the same way, so the annotation doesn't change.

### Production-ready suggestions

1. **CI on every pull request:**
   - `helm lint`
   - `helm template` plus kubeconform with the CRD schemas
   - yamllint
   - gitleaks secret scanning
   - Trivy config scanning
   - branch protection with required review
2. **Image pipeline in CI.**
   - The GitHub Actions design in `tis-v2-release/docs/ci` builds, versions and pushes images on every merge. Add Trivy image scanning and cosign signing.
   - Make it refuse an existing tag, as `tis-push` does. Its version counter comes from git tags, so start it above the highest tag already in the registry, or it can overwrite one.
3. **Enforce immutability at the registry.** Harbor tag-immutability rules, plus TLS, authentication and vulnerability scanning.
4. **Record releases in Git.**
   - Have `tis-release.py` commit the `values.yaml` change, or open a pull request, so Git always shows what is deployed.
   - With ArgoCD, Argo CD Image Updater or Renovate can do the same.
5. **Version the remaining images.** Pin `osrm-backend`, `maplibre/martin` and `nginx:stable-alpine` to versions, and mirror the Docker Hub images in the registry.
6. **One chart, many sites.** Version the chart (`Chart.yaml`), keep one values file per site, and promote the same image versions from sandbox to staging to production.

```mermaid
flowchart LR
    pr["Pull request"] --> ci["CI: helm lint, kubeconform,<br/>gitleaks, Trivy config"]
    ci -->|"review + merge"| main["main branch<br/>charts + values-SITE.yaml"]
    appcode["App repo merge"] --> build["Build image"]
    build --> scan["Trivy scan"]
    scan --> sign["cosign sign"]
    sign --> reg["Harbor: TLS, auth,<br/>immutable vX.Y.Z tags"]
    reg -->|"new version: values PR"| pr
    main --> deploy["helm upgrade or GitOps<br/>per site"]
    deploy --> sandbox["sand-office"]
    deploy --> staging["staging"]
    deploy --> prod["production sites"]
```

---

## 11. Observability: logging, metrics and alerting

### How it works today

| Signal | Today | Gap |
|---|---|---|
| **Application logs** | Apps write files through `itspelogger` to a log volume per service (`/itspe-logs`, NFS). Only part of the output also goes to stdout | Logs are split between NFS files and stdout. Deleted-while-open files pile up as `.nfs*` files on NFS. The RQ log volumes are 3 bytes (`logPvcSize: 3`) |
| **Log shipping** | Grafana Alloy v1.23.0 (chart 1.17.0), a DaemonSet on 5 nodes. It tails a **fixed list** of 13 label selectors through the Kubernetes API (`loki.source.kubernetes`) and pushes to Loki | **Clustering is off**, so every Alloy pod tails every listed pod: each line is read about 5 times. A typo (`app=app=services-api-grpc`) means **services-api logs are never collected**. Not collected at all: vasd-receiver, tis-web, gps-listner, osrm, martin, junction-proxy, Envoy, EMQX, Redis, Kubernetes events. Alloy has no resource requests |
| **Log storage** | Loki 3.3, single binary on `38.109.10.127:3100`, shared by several sites (`cepl_*`, `fms-*`) | **No authentication or tenants.** It accepts pushes and queries from anyone, over plain HTTP on a public IP. 3-day retention on local disk, and a 4 MB/s ingest limit shared by every site. Streams carry only `job` and `instance` labels, with no site, namespace, app or level |
| **Metrics** | metrics-server only, for the HPAs and `kubectl top` | **No Prometheus.** The playbook exists but isn't installed. No node, Kubernetes-state, application, Envoy, Redis, MySQL or EMQX metrics, and no history |
| **Dashboards** | Grafana 13.2 on `38.109.10.127:3000`, with Loki as its data source | No metrics data source, so no infrastructure or service dashboards |
| **Alerting** | tis-api sends device and fault alerts to Grafana OnCall (the `[GRAFANA]` section of its config) | **No infrastructure alerting.** The 2026-12-21 worker4 memory exhaustion was found by hand, not by an alert |
| **Tracing** | None | Hard to follow one request across tis-api, tis-api-grpc, services-api and the platform |

```mermaid
flowchart LR
    subgraph cluster["sand-office cluster"]
        pods["App pods"] -->|"itspelogger files"| pvc[("Log volumes on NFS")]
        pods -->|"stdout, partly"| kapi["kube-apiserver"]
        alloy["Alloy x5, clustering off<br/>fixed list of 13 selectors"] -->|"each pod tailed 5 times"| kapi
        ms["metrics-server"] --> hpa["HPAs"]
        tisapi["tis-api"]
    end
    alloy -->|"plain HTTP, no auth"| loki["Loki 3.3, .127<br/>shared by all sites, 3 days"]
    loki --> grafana["Grafana 13.2, .127"]
    tisapi -->|"alert webhooks"| oncall["Grafana OnCall"]
```

### Target architecture

The industry-standard setup for this size is **one central Grafana stack with a tenant per site**:
- **Loki** for logs, **Mimir** (or Prometheus) for metrics, **Tempo** for traces, **Grafana** for dashboards and alerting.
- On each cluster, the **`grafana/k8s-monitoring` Helm chart**. It deploys Alloy for pod logs and Kubernetes events, plus kube-state-metrics, node-exporter and the kubelet/cAdvisor scrapes, with standard labels.

This matches the shared Loki and Grafana already on `.127`, and replaces the hand-written Alloy configuration.

```mermaid
flowchart LR
    subgraph site["Each cluster, e.g. sand-office"]
        apps["Apps: JSON logs on stdout,<br/>/metrics, OpenTelemetry traces"]
        envoy["Envoy: access logs + metrics"]
        exp["redis, mysqld, EMQX,<br/>blackbox exporters"]
        ksm["kube-state-metrics,<br/>node-exporter, kubelet"]
        ev["Kubernetes events"]
        alloy["Alloy, k8s-monitoring chart<br/>node-local log collection,<br/>labels cluster, namespace, app, container"]
        apps --> alloy
        envoy --> alloy
        exp --> alloy
        ksm --> alloy
        ev --> alloy
    end
    subgraph central["Central observability, .127"]
        gw["HTTPS + auth per tenant"]
        loki["Loki<br/>object storage, 30 days"]
        mimir["Mimir or Prometheus<br/>metrics, 15-30 days+"]
        tempo["Tempo<br/>traces"]
        graf["Grafana<br/>dashboards, SLOs, alert rules"]
    end
    alloy -->|"tenant sand-office"| gw
    gw --> loki
    gw --> mimir
    gw --> tempo
    loki --> graf
    mimir --> graf
    tempo --> graf
    graf -->|"alerts"| oncall["Grafana OnCall<br/>or Google Chat"]
```

### Recommendations

| Priority | Recommendation | Why |
|---|---|---|
| **P0** | **Fix the current Alloy config.** Correct the `app=app=services-api-grpc` typo (`ansible-playbook/playbooks/tis_services/config/alloy-values.yaml:82`). Enable clustering (Helm value `alloy.clustering.enabled: true`, plus a `clustering { enabled = true }` block in each `loki.source.kubernetes`). Add `external_labels = { cluster = "sand-office" }` to `loki.write`. Give Alloy resource requests | Collects the missing services, stops the 5× duplicate reads, and makes the site visible in every query |
| **P0** | **Secure Loki.** Turn on `auth_enabled` with one tenant per site. Put Loki and Grafana behind a reverse proxy with TLS and basic auth or mTLS. Allow only the site IPs in the firewall | Today anyone who can reach `38.109.10.127:3100` can read every site's logs or push fake ones, and the logs cross the internet unencrypted |
| **P0** | **Add infrastructure metrics and alerts** (the starter rules below). The quickest route is the `grafana/k8s-monitoring` chart remote-writing to Mimir or a Prometheus next to Grafana. The alternative is `kube-prometheus-stack` in the cluster | The worker4 outage would have alerted on node memory before it hung |
| **P1** | **Collect logs on each node from `/var/log/pods`** (k8s-monitoring `podLogs`, or `loki.source.file` with a node filter), for **every namespace**, with the labels `cluster`, `namespace`, `pod`, `container`, `app` and `level`. Add Kubernetes events | The standard Kubernetes logging pattern: no API-server load, no per-app list to maintain, and nothing missed when a new service is added |
| **P1** | **Applications log JSON to stdout** (an `itspelogger` stdout handler with `level`, `service`, `trace_id`), then drop the NFS log volumes | One pipeline and one retention policy. Removes the NFS write load and the `.nfs*` files. Follows the Kubernetes logging guidance |
| **P1** | **Exporters:** `redis_exporter` (memory and queue length through `--check-keys`), `mysqld_exporter`, EMQX's built-in Prometheus endpoint, Envoy proxy metrics, and the blackbox exporter for `/tis/docs` and the gRPC health checks | The dependencies that actually take TIS down: Redis growth, MySQL, MQTT, the gateway |
| **P1** | **Retention and storage.** Move Loki to object storage (MinIO or S3) with 14–30 days for production and longer in the object store if compliance requires it. Raise the per-tenant ingest limits. Keep 15–30 days of metrics locally and longer, downsampled, for capacity planning | Today 3 days of logs on one disk is shared by every site, which is too short for incident review |
| **P1** | **Dashboards as code.** Use the Kubernetes mixin and node-exporter dashboards, plus one RED dashboard per service (rate, errors, duration) and business views (devices online, GPS packets per minute, queue depth). Keep the dashboard JSON in Git and provision it | Reproducible and reviewable, instead of hand-edited in the UI |
| **P2** | **SLOs with burn-rate alerts** for tis-api, tis-api-grpc and the device intake, for example 99.5% availability and a p95 latency target, using Grafana SLO or Sloth | Pages people for user-facing impact instead of every pod restart |
| **P2** | **Tracing with OpenTelemetry.** Python gRPC and HTTP auto-instrumentation, then Alloy's OTLP receiver, then Tempo. Put the `trace_id` in log lines | Follow one request across services, and jump from a log line to its trace |
| **P2** | **Meta-monitoring.** Alert when Alloy drops log entries or Loki rejects pushes (a `loki-canary` already runs against this Loki) | Catches the pipeline itself failing quietly |

**Starter alert rules.** These use standard metric names from kube-state-metrics, node-exporter, the exporters and Alloy.

| Alert | Expression (PromQL) | For |
|---|---|---|
| Node not ready | `kube_node_status_condition{condition="Ready",status="true"} == 0` | 2m |
| Node memory low | `node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes < 0.10` | 5m |
| Pod crash-looping | `increase(kube_pod_container_status_restarts_total[15m]) > 3` | 0m |
| Deployment replicas unavailable | `kube_deployment_status_replicas_unavailable > 0` | 10m |
| HPA at maximum | `kube_horizontalpodautoscaler_status_current_replicas >= kube_horizontalpodautoscaler_spec_max_replicas` | 15m |
| Volume almost full | `kubelet_volume_stats_used_bytes / kubelet_volume_stats_capacity_bytes > 0.80` | 15m |
| Redis memory near its request | `redis_memory_used_bytes > 8.5e9` (request 9Gi) | 15m |
| MySQL down | `mysql_up == 0` | 1m |
| RQ queue backlog | `redis_key_size{key=~"rq:queue:.*"} > 1000` | 10m |
| Gateway 5xx ratio | `sum(rate(envoy_cluster_upstream_rq_xx{envoy_response_code_class="5"}[5m])) / sum(rate(envoy_cluster_upstream_rq_total[5m])) > 0.05` | 5m |
| Log shipping failing | `increase(loki_write_dropped_entries_total[10m]) > 0` | 0m |
| Aggregated API unavailable | `max by (name) (aggregator_unavailable_apiservice) > 0` | 5m |
| Control-plane certificate expiring | `x509_cert_not_after - time() < 30 * 86400` (x509-certificate-exporter on the masters, reading `/var/snap/microk8s/current/certs`) | 1h |
| Node disk filling | `node_filesystem_avail_bytes{mountpoint="/"} / node_filesystem_size_bytes{mountpoint="/"} < 0.15` | 15m |
| Certificate expiring (once TLS is on) | `certmanager_certificate_expiration_timestamp_seconds - time() < 14 * 86400` | 1h |

The quick fix for the current Alloy config looks like this. Repeat the `clustering` block in every
`loki.source.kubernetes` component. The URL, tenant and credentials are placeholders for once Loki has
TLS and auth:

```alloy
loki.source.kubernetes "office_sand_tis_api_grpc" {
  targets    = discovery.kubernetes.office_sand_tis_api_grpc.targets
  forward_to = [loki.write.default.receiver]
  clustering {
    enabled = true
  }
}

loki.write "default" {
  endpoint {
    url       = "https://loki.example.internal/loki/api/v1/push"
    tenant_id = "sand-office"
    basic_auth {
      username = "sand-office"
      password = sys.env("LOKI_PASSWORD")
    }
  }
  external_labels = { cluster = "sand-office" }
}
```

---

## 12. Security

### How it works today

| Area | Current state |
|---|---|
| Secrets in Git | Plaintext credentials are committed: database passwords, SMTP/SMS/WhatsApp/social tokens (`tis/configs/tis-api/*.ini`), a GCP service-account key (`tis-platform`), the ArgoCD repo SSH key, the Proxmox API token and root password (`providers.tf`), VM passwords (tfstate), the Teleport join token and the Ansible SSH password |
| Application auth | One static `auth-licence` / `auth-client` pair shared by every service and client |
| Database | All services use MySQL `root` |
| Exposure | Redis and the admin UIs are no longer published on `.200` (closed at the gateway cutover), but Redis still has no auth inside the cluster. EMQX has its default dashboard login and no client authentication. NodePorts expose martin and neptunev4 |
| Transport | No TLS at the edge; plain-HTTP registry; logs go to Loki over plain HTTP across the internet |
| Observability | Loki on `38.109.10.127` has no authentication: anyone who can reach it can read or push logs for every site |
| Hosts | SSH password login enabled by cloud-init |
| Certificates | MicroK8s control-plane certificates renewed 2026-12-22 (earliest expiry 2027-12-10). Nothing monitors their expiry yet |
| Cluster | No NetworkPolicies, no Pod Security Admission. Third-party images on moving tags (`osrm-backend:latest`, `maplibre/martin:latest`, `nginx:stable-alpine`) |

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
    gitclean["Git without secrets<br/>gitleaks in CI"] --> argo["helm upgrade or GitOps"]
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
| Edge | Envoy Gateway, 2 proxy replicas with a PDB | Survives one proxy or node failure | Done; add a device gateway |
| tis-platform | 1 pod, 7 adapters | All adapters stop | One Deployment per adapter |
| tis-web, tis-api | 1 pod each | GUI or REST down | 2+ replicas |
| Redis | Standalone, about 7.2 GiB, fits only on worker4 | Queues, cache and pub/sub down; tis-api-grpc crash-loops (seen on 2026-12-21) | Sentinel or replication, smaller cache with TTLs |
| rqlite | 1 replica, no persistence | Data lost on restart | 3 replicas, persistent |
| Registry | One external host | With version tags (`IfNotPresent`), pods restart on nodes that already have the image. New nodes and new versions can't pull | Harbor + mirror |
| Loki + Grafana | One external host, shared by every site | No logs or dashboards for any site | Object storage, backups, HA later |
| Control-plane certificates | Renewed 2026-12-22, no expiry alert | An expired `front-proxy-client.crt` breaks metrics and autoscaling through that master. An expired `server.crt` breaks all API access to it | Expiry alert 30 days ahead, yearly renewal |
| worker4 | Only node with room for Redis (9Gi) and Portainer's local volume | Redis down, so tis-api-grpc crash-loops; Portainer down | Smaller Redis (TTLs) or a second large node; Portainer on NFS |

### Production-ready suggestions

1. **Set RPO and RTO targets per data set**, for example MySQL RPO 5 minutes and RTO 1 hour, and design the backups to meet them.
2. **Cluster state is almost all in Git.** A new cluster can be rebuilt with Terraform and Ansible plus the `helm upgrade` commands in [section 14](#14-deployment-guide); data comes back from backups. Two gaps remain:
   - The image versions are recorded in `tis/values.yaml`, but only in db1's working copy until they are committed and pushed.
   - The Helm user values are stored only in the cluster (`helm get values tis`). Keep them in a values file in Git.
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
    gitrepo -->|"Terraform + Ansible + Helm rebuild"| newk8s["Rebuilt cluster"]
    objs -->|"restore"| newk8s
    nas2 -->|"remount"| newk8s
```

---

## 14. Deployment guide

### Prerequisites

- Access to the Proxmox cluster.
- Terraform 1.x, Ansible (ansible-core 2.14 or later, with the `kubernetes.core` collection), kubectl and **Helm 4** (v4.3.3 on db1, previous binary kept as `/usr/local/bin/helm-v4.2.4.bak`; Helm 3 works, but use `--atomic` instead of `--rollback-on-failure`).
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
ansible all -i inventory.yml -b -m command -a "snap refresh --hold microk8s"   # no unattended MicroK8s updates

ansible-playbook playbooks/nfs.yml
ansible-playbook playbooks/mk8s-addons.yml
ansible-playbook playbooks/tis_services/emqx.yml
ansible-playbook playbooks/tis_services/envoy-gateway.yml   # Gateway API edge on 192.168.75.200
ansible-playbook playbooks/tis_services/redis.yml
ansible-playbook playbooks/tis_services/rqlite.yml
ansible-playbook playbooks/tis_services/alloy.yaml          # fix it first, see section 11
ansible-playbook playbooks/tis_services/keda.yml
# Optional, not installed on sand-office today:
# ansible-playbook playbooks/tis_services/cert-manager.yml  # TLS on the gateway
# ansible-playbook playbooks/tis_services/prometheus.yaml   # metrics + alerting (see section 11 for the recommended stack)
# ansible-playbook playbooks/tis_services/argocd.yaml       # GitOps; creates the tis and fast ArgoCD apps
```

### Step 3: Applications (Helm)

1. Edit `tis/values.yaml`:
   - `common.*`: MySQL, Redis, MQTT and rqlite endpoints
   - `services.*`: images and resources
   - `serviceEndpoints.*`: service names and ports
2. On db1 as root, from `/home/sand-office-db1/tis-v3-release`:
   ```bash
   helm upgrade --install tis ./tis -n default --wait --timeout 10m --rollback-on-failure
   helm upgrade --install itspe-fast ./itspe-fast -n default
   ```
   Later image releases go through `scripts/tis-release.py` ([section 10](#10-delivery-releases-and-images)).
3. The other charts are manual:
   ```bash
   helm upgrade --install predex ./predex -n default
   helm upgrade --install algo-v3 ./algo-v3 -n default
   helm upgrade --install neptunev4 ./neptunev4 -n default -f neptunev4/secrets.yaml
   ```
4. Verify with `kubectl get pods`, `helm list -A` and `kubectl get gateway,httproute,grpcroute,tcproute -A`.

#### Chart files

| File | Purpose |
|---|---|
| `values.yaml` | All settings used by the templates |
| `configs/` | Application `.ini` and `.json` files, rendered with `tpl` into ConfigMaps |
| `templates/deployments.yaml`, `tis-platform-deployment.yml` | Workloads |
| `templates/services.yaml`, `hpa.yaml`, `pdb.yaml` | Services, autoscaling, disruption budgets |
| `templates/pv.yml`, `pvc.yaml` | The `uploads` volume and log/cache volumes |
| `templates/ingress.yaml`, `ing.yaml` | Old ingress-nginx rules, switched off (`legacyIngress.enabled: false`) at the gateway cutover; safe to delete |
| `templates/gateway/` | Gateway API resources (`gateway.enabled`): gateways, HTTP/gRPC/TCP routes, policies, certificate |

### Step 4: Gateway API migration (done)

The cutover from ingress-nginx to Envoy Gateway was completed on sand-office (commit `26f4a7c`): `gateway.enabled: true`, `gateway.web.ip: 192.168.75.200`, `legacyIngress.enabled: false`, and ingress-nginx uninstalled. For another site still on ingress-nginx, the procedure was:

1. **Install with no traffic.** Add a free LAN test IP to `gateway_pool_ips` in `ansible-playbook/group_vars/all.yml` and run `envoy-gateway.yml`.
2. **Parallel run.** Set `gateway.enabled: true` and `gateway.web.ip: <test IP>` in `tis/values.yaml`, set `gateway.enabled: true` in `itspe-fast/values.yaml`, and `helm upgrade` both. nginx keeps serving the main IP.
3. **Test against the test IP.**
    ```bash
    curl -I http://<test-ip>/gui/html/index.html
    curl -I http://<test-ip>:7000/tis/docs
    grpcurl -plaintext <test-ip>:50051 list               # if server reflection is enabled
    kubectl get gateway,httproute,grpcroute,tcproute -A   # all should be Accepted/Programmed
    ```
    Also check a large GUI upload, an MQTT client on port 1883, a VASD post on port 1212, and Teleport app access.
4. **Cutover** (a few seconds of downtime). Set `gateway.web.ip` to the main IP and `helm upgrade`. Then `helm -n ingress-nginx uninstall ingress-nginx`; MetalLB hands the IP to Envoy (`kubectl -n envoy-gateway-system get svc`). Re-run the tests. Rollback: restore the values and re-run `nginx.yml`.
5. **Clean up.** Set `legacyIngress.enabled: false` in both charts. On sand-office, still delete the leftovers: `tis/templates/ingress.yaml`, `itspe-fast/templates/ing.yaml`, `nginx.yml`, `nginx-values.yaml`, `nginx_ip` in `group_vars/all.yml` and the empty `ingress-nginx` namespace.
6. **Harden** (open on sand-office): TLS (`gateway.web.tls`, needs cert-manager), rate limits (`gateway.web.rateLimit`), the device gateway with `allowedCIDRs`, and closing the legacy ports once clients use 443.

Envoy Gateway v1.10 is supported until 2027-05-05. Upgrade the CRDs before each minor upgrade, because Helm doesn't.

---

## 15. Operations quick reference

Run these on `sand-office-db1` as root (`sudo su`), from `/home/sand-office-db1/tis-v3-release`.

| Task | Command |
|---|---|
| Release new image versions | `python3 scripts/tis-release.py --check`, then `python3 scripts/tis-release.py` |
| Apply chart or config changes | `helm upgrade tis tis` (restarts only what changed) |
| Restart everything | `helm upgrade tis tis --set restartedAt=$(date +%s) --wait --timeout 10m` |
| Restart everything, don't wait | `helm upgrade tis tis --set restartedAt=$(date +%s)`, then `kubectl get pods -w` (returns in about 10 s) |
| Restart one workload | `kubectl rollout restart deployment/tis-api-grpc` (`statefulset/` for tis-web and tis-platform) |
| Watch a rollout | `kubectl rollout status deployment/services-api-grpc` |
| Release history and rollback | `helm history tis`, then `helm rollback tis <revision>` |
| Which versions are running | `kubectl get pods -o custom-columns=POD:.metadata.name,IMAGE:.spec.containers[*].image` |
| Pods, restarts, placement | `kubectl get pods -o wide` |
| Memory per pod and node | `kubectl top pods --sort-by=memory`, `kubectl top nodes` |
| Memory requested per node | `kubectl describe node <node> \| grep -A6 "Allocated resources"` |
| Autoscalers | `kubectl get hpa` |
| App logs | `kubectl logs deploy/tis-api-grpc`, or Grafana on `38.109.10.127:3000`: `{job=~"loki.source.kubernetes.office_sand.*"}` |
| One tis-platform adapter's logs | `kubectl logs tis-platform-0 -c itspe-home-telemetry` |
| Gateway status | `kubectl get gateway,httproute,grpcroute,tcproute -A` |
| Envoy proxies | `kubectl -n envoy-gateway-system get pods,svc` |
| Build machine: push a version | `tis-push tis-api` (`--minor`, `--major`, `--list`, `--dry-run`) |
| Build machine: free disk | `docker-cleanup` (never `docker system prune -a`) |
| Certificate expiry (on each master) | `sudo microk8s refresh-certs -c` (SSH from db1: `ssh itspe@192.168.75.101`, `.102`, `.103`) |
| Renew a certificate (one master at a time) | `sudo cp -a /var/snap/microk8s/current/certs /root/certs-backup-$(date +%F) && sudo microk8s refresh-certs -e front-proxy-client.crt` (or `server.crt`); undo with `--undo` |
| MicroK8s update hold | `snap list microk8s` (Notes shows `held`); set it with `sudo snap refresh --hold microk8s` |
| Upgrade MicroK8s | Follow [`docs/microk8s-upgrade-plan.md`](docs/microk8s-upgrade-plan.md) |
| Watch the cluster interactively | `k9s --readonly` (guide: [`docs/k9s-commands.md`](docs/k9s-commands.md)) |

### Troubleshooting

- **Pod in CrashLoopBackOff:** check `kubectl logs <pod> --previous`. `Error 111 connecting to redis-master...` means Redis is down or still starting. Check `kubectl -n redis get pods`.
- **Pod stuck in Init:** it is waiting for `tis-api` (`/tis/docs`) or `tis-api-grpc`. Fix those first.
- **Node NotReady with ping still answering:** usually memory exhaustion. If SSH accepts connections but login times out, the guest is starved. In Proxmox use **Reset** (or Stop, then Start), because a graceful Reboot can hang. Afterwards, find out what overpacked the node: `kubectl describe node`.
- **`helm upgrade` fails with "must be less than or equal to memory limit of 0":** an empty `limits.memory` in a template. Leave the key out instead (see [section 10](#10-delivery-releases-and-images)).
- **A Helm revision shows `failed` although the pods are fine:** run `helm upgrade tis tis` again with the same values. It records a `deployed` revision without restarting anything.
- **A pod runs an unexpected image:** `kubectl get pod <pod> -o jsonpath='{.status.containerStatuses[*].imageID}'` shows the digest, and `tis-push <image> --list` on the build machine shows the versions.
- **`kubectl top` fails, or an APIService shows `False`:** look for `x509: certificate has expired` in the metrics-server or KEDA logs. That means a master's `front-proxy-client.crt` has expired. Run `sudo microk8s refresh-certs -c` on each master and renew it there. To test one API server: `kubectl --server=https://192.168.75.10x:16443 --insecure-skip-tls-verify get --raw /apis/metrics.k8s.io/v1beta1/nodes`.
- **`helm upgrade --wait` doesn't return:** it waits until every pod is ready, up to the timeout. `kubectl get pods | grep -vE "Running|Completed"` shows what it's waiting for. Leave out `--wait` to return straight away.
- **Terraform or Ansible errors:** check that the Proxmox API and the VMs are reachable, and that the credentials are valid.

---

## 16. Production readiness roadmap

Done in December 2026: probe and rollout tuning, graceful shutdown, memory requests on every `tis`
pod, the Redis memory request, versioned images with release tooling, the build cache fix, the
tis-platform database port, the gateway cutover, Helm 4.3.3, the csi-driver-nfs, KEDA and Alloy
upgrades, renewed control-plane certificates, and a hold on automatic MicroK8s updates.

```mermaid
flowchart LR
    subgraph done["Done: December 2026"]
        d1["Fast rollouts,<br/>memory requests"]
        d2["Versioned images,<br/>release tooling"]
        d3["Envoy Gateway edge"]
        d4["Chart upgrades, certificates<br/>renewed, MicroK8s held"]
    end
    subgraph p0["P0: now, security and safety"]
        a1["Rotate committed secrets,<br/>move to External Secrets"]
        a2["Secure Loki: auth, tenants, TLS"]
        a3["Metrics + alerting:<br/>k8s-monitoring, starter rules,<br/>certificate expiry"]
        a4["MySQL + NAS backups,<br/>tested restore"]
        a5["Fix Alloy: typo, clustering,<br/>cluster label"]
    end
    subgraph p1["P1: reliability"]
        b1["3rd Proxmox host,<br/>masters spread"]
        b2["MySQL replica + router"]
        b3["Redis TTLs, split cache and queue,<br/>Sentinel, rqlite x3"]
        b4["HPAs on CPU, PDB fixes,<br/>client gRPC retries"]
        b5["TLS at the gateway,<br/>NetworkPolicies"]
        b6["JSON logs to stdout,<br/>node-local collection"]
        b7["MicroK8s 1.35 then 1.36,<br/>containerd 2"]
    end
    subgraph p2["P2: process and scale"]
        c1["CI checks, scanned,<br/>signed images, Harbor"]
        c2["One chart + values per site,<br/>GitOps"]
        c3["KEDA worker autoscaling"]
        c4["Split tis-platform,<br/>tracing, SLOs"]
    end
    done --> p0
    p0 --> p1 --> p2
```

| Priority | Item | Section |
|---|---|---|
| P0 | Rotate every committed credential; move to External Secrets or Sealed Secrets | [12](#12-security) |
| P0 | Secure Loki (auth, tenant per site, TLS, firewall) | [11](#11-observability-logging-metrics-and-alerting) |
| P0 | Metrics and alerting (k8s-monitoring or kube-prometheus-stack) with the starter rules | [11](#11-observability-logging-metrics-and-alerting) |
| P0 | Fix the Alloy configuration (typo, clustering, `cluster` label, requests) | [11](#11-observability-logging-metrics-and-alerting) |
| P0 | MySQL and NAS backups with a tested restore | [8](#8-storage), [9](#9-data-layer) |
| P0 | Alerts on certificate expiry and unavailable aggregated APIs | [4](#4-cluster-layer-microk8s-and-ansible), [11](#11-observability-logging-metrics-and-alerting) |
| P0 | Turn on rqlite persistence | [5](#5-shared-platform-services) |
| P1 | Redis: TTLs on cache keys, split cache and queue, Sentinel | [5](#5-shared-platform-services), [9](#9-data-layer) |
| P1 | HPAs on CPU; PDBs that allow drains; gRPC client retries | [6.1](#61-tis-chart-core-platform) |
| P1 | Third Proxmox host with the masters spread across hosts | [3](#3-infrastructure-layer-proxmox-and-terraform) |
| P1 | MySQL replica with a router; rqlite x3 | [9](#9-data-layer), [5](#5-shared-platform-services) |
| P1 | TLS at the gateway; NetworkPolicies; EMQX client auth; device gateway | [7](#7-networking-and-traffic), [5](#5-shared-platform-services) |
| P1 | JSON logs to stdout, node-local log collection, longer log retention | [11](#11-observability-logging-metrics-and-alerting) |
| P1 | Rolling node maintenance (MicroK8s updates now held); datastore backups | [4](#4-cluster-layer-microk8s-and-ansible) |
| P1 | MicroK8s 1.34 → 1.35 → 1.36 (containerd 2), following the runbook | [4](#4-cluster-layer-microk8s-and-ansible), [`docs/microk8s-upgrade-plan.md`](docs/microk8s-upgrade-plan.md) |
| P1 | NFS as the default StorageClass; Portainer to NFS; remove orphaned PVCs; free disk on worker2–4 | [8](#8-storage), [4](#4-cluster-layer-microk8s-and-ansible) |
| P2 | CI checks; scanned and signed images; Harbor with immutable tags | [10](#10-delivery-releases-and-images) |
| P2 | One chart with per-site values; GitOps for every app | [10](#10-delivery-releases-and-images) |
| P2 | KEDA autoscaling for workers; split tis-platform; tracing and SLOs | [6](#6-application-layer), [11](#11-observability-logging-metrics-and-alerting) |

---

## 17. Known issues

| # | Issue | Where | Status |
|---|---|---|---|
| 1 | The atms cluster's ArgoCD apps deploy `sand-office` / `tis`, not `atms-k8s/tis` | `atms-k8s/ansible-playbook/playbooks/tis_services/config/argo-deploy-tis.yaml:13-14` | Open |
| 2 | tis-platform `[DATABASE]` hard-coded `db_port=3306` | `tis/configs/tis-platform/config.ini:70` | **Fixed**: uses `common.mysql.port` (3308) |
| 3 | The HPAs scaled on memory with no memory requests | `tis/templates/hpa.yaml`, `tis/values.yaml` | **Fixed**, but the memory HPAs now run at about 80% of a 90% target and only scale up. Switch to CPU ([6.1](#61-tis-chart-core-platform)) |
| 4 | `tis-api` PDB required 2 of 1 replica; single-replica PDBs block node drains | `tis/templates/pdb.yaml` | **Partly fixed**: tis-api PDB is 1. tis-api, tis-web, tis-platform, fast and predex still allow 0 disruptions |
| 5 | Unused values: `tisApiWeb.min/maxReplicas`, `vasd.min/maxReplicas: 0` (vasd still runs 1 pod), `tisApiRQ.replicas: 2` (the Deployment runs 1) | `tis/values.yaml` | Open |
| 6 | martin gets the font directory as a tile source (`--font` is commented out) | `tis/templates/deployments.yaml` | Open |
| 7 | tis-web pointed OSRM at `192.168.75.200:5000`, where nothing listened | `tis/values.yaml` | **Fixed** by the gateway's `legacy-osrm` TCP route |
| 8 | RQ log PVC size `3` has no unit (3 bytes); log PVCs are RWO but shared by many Deployments | `tis/values.yaml` (`tisPlatformRQ`, `tisApiRQ`), `itspe-fast`, `predex` | Open |
| 9 | rqlite persistence is disabled | `ansible-playbook/playbooks/tis_services/config/rqlite-values.yaml` | Open |
| 10 | services-api ConfigMap references a missing `atcc.config.ini` | `tis/templates/configmaps/services-api.yaml:12-13` | Open |
| 11 | vasd-receiver liveness probe had duplicate keys | `tis/templates/deployments.yaml` | **Fixed** |
| 12 | `nfs-static-sc` mount option typo `noloc`; `warn: false` breaks on ansible-core 2.14 and later | `ansible-playbook/playbooks/nfs.yml:118,27` | Open |
| 13 | `script.sh` uses `.Values.servicesEndpoints` (missing in itspe-fast); predex reads `config.webApiWorkers` instead of `config.serverConf.webApiWorkers` | `itspe-fast/configs/itspe-fast/script.sh:15`, `predex/configs/predex/config.ini:93` | Open |
| 14 | `restart-masters.yaml` restarts every master at once | `ansible-playbook/playbooks/restart-masters.yaml` | Open |
| 15 | Committed credentials in configs, Terraform and Ansible, including a Proxmox `root@pam` API token | multiple (see [section 12](#12-security)) | Open, **rotate** |
| 16 | Alloy selector typo `app=app=services-api-grpc`: services-api logs are never shipped | `ansible-playbook/playbooks/tis_services/config/alloy-values.yaml:82` | Open |
| 17 | Alloy DaemonSet without clustering tails every pod from every node (about 5× duplicate reads); no `cluster` label | same file, `alloy.clustering` | Open |
| 18 | Loki on `38.109.10.127` accepts unauthenticated pushes and queries over plain HTTP | external host | Open, **security** |
| 19 | No metrics or alerting stack (Prometheus not installed) | `ansible-playbook/playbooks/tis_services/prometheus.yaml` | Open |
| 20 | Redis grows without bound: 585k keys, only 22k with a TTL, about 7.2 GiB, and it only fits on worker4 | Redis, application code | Open |
| 21 | vasd-receiver and the junction scheduler exit on a refused gRPC call during tis-api-grpc rollouts instead of retrying | application code | Open |
| 22 | `neptune-app` Helm release is in state `failed` | `neptunev4/` | Open |
| 23 | Empty leftover namespaces `ingress-nginx` and `rq-dashboard` | cluster | Open |
| 24 | The source of the old `:sand` image pushes is unknown; the chart no longer uses `:sand`, so those pushes should move to `tis-push` | build process | Open |
| 25 | The planned CI workflow in `tis-v2-release/docs/ci` would overwrite an existing tag if its version counter starts below the registry's highest version | `compose-build-release.yml` | Open, before enabling CI |
| 26 | `front-proxy-client` certificates on master1 and master2 expired on 2026-12-10, breaking metrics-server and KEDA through those masters | MicroK8s certificates | **Fixed** 2026-12-22 (all masters renewed). No expiry alert yet |
| 27 | Snap auto-refresh could update Kubernetes and containerd on every node at once | MicroK8s snap | **Fixed**: held on all nodes |
| 28 | containerd 1.7.29 is past upstream end of life; MicroK8s 1.35 brings containerd 2.1 | MicroK8s snap | Open, see [`docs/microk8s-upgrade-plan.md`](docs/microk8s-upgrade-plan.md) |
| 29 | `microk8s-hostpath` is the default StorageClass: Portainer's data is tied to worker4, and 7 orphaned hostpath PVCs from 2026-07-02 hold local disk | cluster | Open |
| 30 | worker2–4 disks at 82–84% used, just under kubelet's 85% image-cleanup threshold | nodes | Open |
| 31 | `private-registry-setup.yml` stops and starts MicroK8s on every node at once; the nodes also trust an undocumented registry, `103.110.127.42:5000` | `ansible-playbook/playbooks/private-registry-setup.yml` | Open |
| 32 | KEDA 2.18 was older than the cluster's Kubernetes 1.34 and had a critical CVE | `playbooks/tis_services/keda.yml` | **Fixed**: 2.21.2 |
