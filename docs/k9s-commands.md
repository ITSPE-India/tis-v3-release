# k9s on sand-office-db1: commands, screenshots and how the cluster runs

A guide to watching and managing the sand-office cluster with **k9s v0.60.0** from `sand-office-db1`.
Every screenshot was taken from the live cluster on **2026-12-22**, in read-only mode. The charts
use the numbers measured at the same time.

> **Start with `k9s --readonly` when you only want to look.** It turns off delete, kill, edit,
> restart and drain, so a stray key can't change the cluster.

## Contents

1. [Getting in](#1-getting-in)
2. [How k9s works](#2-how-k9s-works)
3. [Reading the screen](#3-reading-the-screen)
4. [The `:` command list](#4-the--command-list)
5. [Filtering](#5-filtering)
6. [Keys](#6-keys)
7. [Logs and describe](#7-logs-and-describe)
8. [What is running: live charts](#8-what-is-running-live-charts)
9. [How things run: the core logic, and where to watch it](#9-how-things-run-the-core-logic-and-where-to-watch-it)
10. [Managing everything from db1](#10-managing-everything-from-db1)
11. [Troubleshooting with k9s](#11-troubleshooting-with-k9s)
12. [Daily health check](#12-daily-health-check)
13. [Observations on 2026-12-22](#13-observations-on-2026-12-22)
14. [The k9s install on db1](#14-the-k9s-install-on-db1)

---

## 1. Getting in

```bash
ssh sand-office-db1@10.8.0.96        # over the VPN; on the office LAN use 192.168.75.112
sudo su                               # only root has a kubeconfig on db1
k9s --readonly                        # look only
k9s                                   # look and change (delete, restart, edit, drain)
```

```mermaid
flowchart LR
    you["You<br/>laptop or build machine"] -->|"VPN 10.8.0.x<br/>or office LAN"| db1["sand-office-db1<br/>192.168.75.112"]
    db1 -->|"sudo su"| root["root shell<br/>/root/.kube/config"]
    root --> k9s["k9s v0.60.0"]
    root --> helm["helm 4, kubectl,<br/>scripts/tis-release.py"]
    k9s -->|"HTTPS :16443<br/>list + watch"| api["Kubernetes API<br/>master1 192.168.75.101"]
    helm --> api
    api --> nodes["8 nodes<br/>3 masters, 4 workers, sumo-server"]
```

Useful start options:

| Command | What it does |
|---|---|
| `k9s --readonly` | No changes possible |
| `k9s -n default` | Start in one namespace |
| `k9s -c deploy` | Start on a given view (here, deployments) |
| `k9s --logoless` | Hide the logo for more room |
| `k9s info` | Show where config, logs and screen dumps are kept |
| `k9s version` | Show the version |

---

## 2. How k9s works

k9s is a terminal program that runs only on db1. **It installs nothing in the cluster.** It reads
root's kubeconfig and talks to the Kubernetes API server like `kubectl` does.

```mermaid
sequenceDiagram
    participant U as You (keyboard)
    participant K as k9s on db1
    participant A as Kubernetes API server
    participant M as metrics-server
    K->>K: read /root/.kube/config and ~/.config/k9s
    K->>A: discover every resource type (built-in + CRDs)
    Note over K: each type becomes a :command
    U->>K: :po
    K->>A: LIST pods, then WATCH for changes
    A-->>K: stream of add, update, delete events
    loop every 2 s (refreshRate)
        K->>M: pod and node CPU / memory
        K->>U: redraw the table
    end
    U->>K: d, y, l (describe, YAML, logs)
    K->>A: GET object / stream logs
    U->>K: r, ctrl-d, e (restart, delete, edit)
    alt started with --readonly
        K-->>U: blocked
    else normal mode
        K->>A: PATCH / DELETE (same as kubectl)
    end
```

Key points:
- **The lists are live.** k9s watches the API, so a pod changes status on screen the moment it changes in the cluster.
- **CPU and memory come from metrics-server.** If those columns show `n/a`, metrics-server or its certificate has a problem (see README section 15, "`kubectl top` fails").
- **Every resource type is a command,** including custom ones (KEDA, Envoy Gateway, MetalLB, Calico). `:aliases` lists all 144 on this cluster.
- **Changes in k9s are real.** Restart, delete, edit and drain do exactly what the `kubectl` equivalent does. Helm doesn't know about them, so the next `helm upgrade` may undo an edit.

Where k9s keeps its files on db1 (root):

| File | Holds |
|---|---|
| `/root/.config/k9s/config.yaml` | Global settings: refresh rate, log window (300 s), UI options |
| `/root/.local/share/k9s/clusters/microk8s-cluster/sand/config.yaml` | Per-context settings: default namespace (`all`), favourite namespaces (keys 0–7) |
| `/root/.config/k9s/aliases.yaml` | Short names: `dp`, `sec`, `jo`, `cr`, `crb`, `ro`, `rb`, `np` |
| `/root/.local/state/k9s/k9s.log` | k9s's own log |
| `/root/.local/state/k9s/screen-dumps/` | Files saved with `ctrl-s` |

---

## 3. Reading the screen

![k9s pod list, all namespaces](images/k9s/01-pods-all.svg)

| Area | Shows |
|---|---|
| Top left | Context `sand` (`[R]` after it means read-only mode), cluster `microk8s-cluster`, k9s and Kubernetes versions, total cluster CPU and memory use |
| Top middle | Favourite namespaces: press `0`–`7` to switch (`0` = all) |
| Top right | The keys that work on this screen (changes per view) |
| Title bar | Resource, namespace and count, for example `pods(all)[75]`. A filter shows as `</tis->` |
| Table | Live rows. `%CPU/R` and `%MEM/R` are percent of the pod's **request**; `n/a` means no request is set |
| Bottom | Breadcrumbs of where you've been, and messages |

Row colours: **red** means an error, **orange** means starting or changing, and **grey** means
completed or terminating. Other colours are healthy.

---

## 4. The `:` command list

Type `:`, the command, then Enter. `Tab` completes and `Esc` cancels. A namespace after the
command limits the view, for example `:po redis`. Use `all` for every namespace.

### 4.1 Built into k9s

| Command | Shows |
|---|---|
| `:pulses` / `:pu` | Cluster dashboard: counts and CPU and memory graphs. Start here |
| `:xray deploy default` | Tree: deployment → pod → containers, ConfigMaps, volumes. Also `po`, `svc`, `sts`, `ds`, `rs` |
| `:aliases` / `:a` (or `ctrl-a`) | Every command k9s knows on this cluster |
| `:helm` | Helm releases (tis, itspe-fast, predex, neptune-app, ...) |
| `:ns` | Namespaces. Select one and press `u` to make it the current one |
| `:ctx` | Kubernetes contexts. There is one: `sand` |
| `:screendump` / `:sd` | Files saved with `ctrl-s` |
| `:benchmarks` / `:bench` | Results of HTTP benchmarks (`b` on a service or port-forward) |
| `:q` / `:quit` | Exit |

> **`:popeye` is not in k9s v0.60.0.** Older guides list it, but it now fails with "command not
> found". Use the standalone `popeye` tool if you need a cluster scan.

![k9s pulses dashboard](images/k9s/02-pulses.svg)

`:pulses` shows totals for nodes, namespaces, services, events, pods, deployments, replica sets,
stateful sets, daemon sets and jobs. The CPU and memory graphs cover the last hour for the whole
cluster: 15% of 60 cores and 34% of 77 GiB at the time.

![k9s xray tree of deployments in default](images/k9s/05-xray.svg)

`:xray` is the quickest way to see what a deployment is made of: its pods, the service account
(💳), containers including init containers like `wait-for-tis-api` (🐳), ConfigMaps (🗺) and
volumes (🎟).

![k9s aliases view](images/k9s/13-aliases.svg)

![k9s helm releases](images/k9s/11-helm.svg)

`:helm` shows the same as `helm list`. `neptune-app` shows `failed` here; see
[section 13](#13-observations-on-2026-12-22).

![k9s namespaces](images/k9s/12-namespaces.svg)

### 4.2 Applications and workloads

| Command | Shows | Watch for |
|---|---|---|
| `:po` / `:pods` | Pods: ready, status, restarts, CPU, memory, IP, node | `RESTARTS` going up, status not `Running` |
| `:deploy` / `:dp` | Deployments: ready / up-to-date / available | `READY` less than desired |
| `:sts` | StatefulSets: tis-web, tis-platform, redis, emqx, rqlite | |
| `:ds` | DaemonSets: one pod per node (calico, alloy, metallb speaker) | Fewer pods than nodes |
| `:rs` | ReplicaSets: one per version of each deployment | Old ones with pods still running |
| `:svc` | Services: type, cluster IP, ports | |
| `:ep` | Endpoints: which pod IPs get a service's traffic | Empty means no ready pods behind it |
| `:hpa` | Autoscalers: current vs target, replicas | Replicas stuck at max |
| `:jobs` / `:jo`, `:cj` | Jobs and CronJobs | Failed jobs |
| `:cm`, `:sec` | ConfigMaps and Secrets | |
| `:ev` | Events: warnings, OOM kills, image pull errors, scheduling failures | Any `Warning` |

![k9s deployments in default](images/k9s/04-deployments.svg)

![k9s pods in default](images/k9s/18-pods-default.svg)

`:po default` with live CPU (millicores) and memory (MiB). `%MEM/R` is use as a percent of the
pod's memory request; `n/a` in `%CPU/R` means the pod has no CPU request.

![k9s services in default](images/k9s/07-services.svg)

![k9s horizontal pod autoscalers](images/k9s/10-hpa.svg)

The `TARGETS` column shows current use against the target. Here tis-api-grpc is at 81% of its
90% memory target, so it stays at its 4 minimum replicas.

> **Events are often empty here.** The API server keeps events for a short time (one hour by default), and on
> 2026-12-22 there were none at all. When something has just gone wrong, check the pod's
> **describe** (`d`). Its `Events:` section at the bottom shows the same information.

### 4.3 Nodes, storage and cluster

| Command | Shows |
|---|---|
| `:no` | Nodes: status, pod count, CPU and memory used vs allocatable |
| `:pvc`, `:pv`, `:sc` | Volume claims, volumes, storage classes (`nfs-dynamic-sc`, `microk8s-hostpath`) |
| `:pdb` | Pod disruption budgets: how many pods may be down at once |
| `:quota`, `:limits` | Resource quotas and limit ranges |
| `:pc` | Priority classes |
| `:lease` | Leader-election leases (controller health) |
| `:crd` | Every custom resource type installed |
| `:sa`, `:ro`, `:rb`, `:cr`, `:crb` | Service accounts and access rules (RBAC) |
| `:csr` | Certificate signing requests |
| `:apiservices` | Registered APIs; `False` on `metrics.k8s.io` means `kubectl top` is broken |

![k9s nodes](images/k9s/03-nodes.svg)

`%CPU` and `%MEM` are **actual use** compared with what the node can give pods (`CPU/A`,
`MEM/A`). `TAINTS` = 1 on the masters and sumo-server means only pods that tolerate the taint
are placed there.

![k9s persistent volume claims](images/k9s/19-pvc.svg)

![k9s pod disruption budgets](images/k9s/20-pdb.svg)

`ALLOWED-DISRUPTIONS` = 0 means a node drain can't evict that pod normally. That is the case
for every single-replica tis, fast and predex workload. See `docs/microk8s-upgrade-plan.md`.

### 4.4 Add-ons in this cluster

| Add-on | Commands | What it is for |
|---|---|---|
| Envoy Gateway | `:gtw`, `:gc`, `:httproutes`, `:grpcroutes`, `:tcproutes`, `:btp`, `:ctp`, `:sp`, `:eproxy`, `:refgrant` | All LAN traffic on 192.168.75.200 |
| KEDA | `:so`, `:sj`, `:ta`, `:cta` | Event-driven autoscaling (installed, not used by tis yet) |
| MetalLB | `:ipaddresspools`, `:l2advertisements`, `:servicel2statuses` | Gives the gateway its LAN IP |
| Calico | `:ippools`, `:caliconodestatuses`, `:ipamblocks`, `:globalnetworkpolicies` | Pod networking |
| Network policy | `:netpol` / `:np` | |
| Grafana Alloy | `:podlogs` | Log shipping to Loki |
| Ingress | `:ing`, `:ingressclasses` | Legacy; ingress-nginx is uninstalled |

![k9s gateways](images/k9s/08-gateways.svg)

`PROGRAMMED True` with address `192.168.75.200` means Envoy is serving the gateway. `False`
means it isn't, and nothing on the LAN can reach the apps.

![k9s httproutes](images/k9s/09-httproutes.svg)

---

## 5. Filtering

| Typed | Result |
|---|---|
| `:po default` | Pods in `default` only |
| `:po all` | Pods in every namespace |
| `:po /api` | Pods whose name contains `api` |
| `:po app=tis-api-grpc` | Pods with that label |
| `:po default -f grpc` | Fuzzy match on name |
| `/tis-` (inside a list) | Filter the current list |
| `/error\|fail` | Regex: either word |
| `/!Running` | Hide rows that match, so you see only pods that aren't running |
| `/-l app=redis` | Filter by label |
| `Esc` | Clear the filter |

![k9s pods filtered with /tis-](images/k9s/22-filter.svg)

![k9s pods in default filtered to osrm](images/k9s/15-pods-filtered.svg)

---

## 6. Keys

![k9s help screen](images/k9s/14-help.svg)

`?` shows every key for the current view. These are the ones you'll use most.

**Moving around**

| Key | Action |
|---|---|
| `j` / `k` or arrows | Down / up |
| `g` / `Shift-G` | Top / bottom |
| `Enter` | Open (deployment → pods → containers) |
| `Esc` or `q` | Back |
| `-` | Previous command (like `cd -`) |
| `[` / `]` | Command history back / forward |
| `0`–`7` | Favourite namespaces (`0` = all) |

**Looking (safe in read-only mode)**

| Key | Action |
|---|---|
| `d` | Describe, with events at the bottom |
| `y` | YAML |
| `l` | Logs |
| `p` | Logs of the previous container, from before the last restart |
| `o` | Show the pod's node |
| `Shift-J` | Jump to the owner (pod → ReplicaSet → Deployment) |
| `z` | ReplicaSets of a deployment |
| `u` | On a ConfigMap, Secret or PVC: what uses it |
| `Shift-C` / `Shift-M` | Sort by CPU / memory |
| `Shift-S` / `Shift-A` / `Shift-N` | Sort by status / age / name |
| `ctrl-w` | Wide columns |
| `ctrl-z` | Show only faulty resources |
| `c` / `n` | Copy name / namespace |
| `ctrl-s` | Save the list to a file (`:sd` to view) |

**Changing the cluster (blocked by `--readonly`)**

| Key | Where | Action | Same as |
|---|---|---|---|
| `r` | Deployment, StatefulSet, DaemonSet | Rolling restart | `kubectl rollout restart` |
| `s` | Pod | Shell into the container | `kubectl exec -it` |
| `a` | Pod | Attach | `kubectl attach` |
| `Shift-F` | Pod, service | Port-forward to db1 | `kubectl port-forward` |
| `e` | Anything | Edit the live YAML (Helm may undo it later) | `kubectl edit` |
| `ctrl-d` | Anything | Delete, with confirmation. **On `:helm` this uninstalls the release** | `kubectl delete` / `helm uninstall` |
| `ctrl-k` | Anything | **Kill immediately, no confirmation** | `kubectl delete --now` |
| `t` | CronJob | Run it now | `kubectl create job --from` |
| `ctrl-l` | ReplicaSet | Roll back to this version | `kubectl rollout undo` |
| `u` | Node | Cordon / uncordon | `kubectl cordon` |
| `r` | **Node** | **Drain** (read `docs/microk8s-upgrade-plan.md` first) | `kubectl drain` |

---

## 7. Logs and describe

![k9s logs view](images/k9s/16-logs.svg)

In the log view:

| Key | Action |
|---|---|
| `0` | Tail (newest lines, keep following) |
| `1` | Head (from the start) |
| `2`–`6` | Last 1 min, 5 min, 15 min, 30 min, 1 h |
| `s` | Autoscroll on / off |
| `Shift-L` | Lock columns |
| `Shift-C` | Clear the screen |
| `c` | Copy |
| `w` | Wrap long lines |
| `t` | Show timestamps |
| `f` | Full screen |
| `/` | Search the logs |
| `ctrl-s` | Save the logs to a file |

`Waiting for logs...` means the container wrote nothing in the time window. The default window
is 5 minutes (`sinceSeconds: 300`). Press `6` for the last hour, or `0` for the tail.

For `tis-platform-0`, which has 7 containers, press `Enter` on the pod first, then `l` on the
container you want (for example `itspe-home-telemetry`).

![k9s describe deployment tis-api-grpc](images/k9s/17-describe.svg)

Describe answers most "why" questions:
- **Image:** which version is running (`v3.95.1`).
- **Annotations:** `checksum/...` changes when the config changes; `tis/restarted-at` changes on a forced restart.
- **Probes:** startup, readiness and liveness settings.
- **Requests:** memory reserved for the pod.
- **Events** (scroll down): scheduling, pulls, probe failures, OOM kills.

---

## 8. What is running: live charts

Measured on 2026-12-22 at about 17:40 IST: 8 nodes, 75 pods, all `Running`.

**Memory reserved by pod requests on each node (% of allocatable).** This decides where new pods
can be placed. A pod that requests more than a node has left won't be scheduled there.

```mermaid
xychart-beta
    title "Memory requested, % of node allocatable"
    x-axis ["master1", "master2", "master3", "worker1", "worker2", "worker3", "worker4", "sumo"]
    y-axis "% requested" 0 --> 100
    bar [1, 1, 4, 64, 52, 40, 88, 34]
```

**Memory actually used on each node (% of allocatable).** worker4 has 88% requested but uses
54%, because Redis reserves 9 GiB for its growth.

```mermaid
xychart-beta
    title "Memory used, % of node allocatable"
    x-axis ["master1", "master2", "master3", "worker1", "worker2", "worker3", "worker4", "sumo"]
    y-axis "% used" 0 --> 100
    bar [54, 45, 40, 64, 44, 41, 54, 11]
```

**CPU used on each node, in millicores** (1000 = one core). Allocatable is 4 cores on the masters,
8 on the workers and 16 on sumo-server. worker1 and worker3 are high because of the two
`tis-platform-rq-worker` pods, at about 2.9 cores each.

```mermaid
xychart-beta
    title "CPU used per node (millicores)"
    x-axis ["master1", "master2", "master3", "worker1", "worker2", "worker3", "worker4", "sumo"]
    y-axis "millicores" 0 --> 8000
    bar [617, 459, 333, 3419, 252, 3409, 452, 211]
```

**Pods by namespace** (75 in total):

```mermaid
pie showData
    title Pods by namespace
    "default (apps)" : 26
    "kube-system" : 22
    "metallb-system" : 8
    "alloy" : 5
    "envoy-gateway-system" : 4
    "keda" : 3
    "emqx" : 3
    "redis, rqlite, rq-dashboard, portainer" : 4
```

**Pods by node:**

```mermaid
pie showData
    title Pods by node
    "worker1" : 19
    "worker2" : 15
    "worker3" : 14
    "worker4" : 10
    "sumo-server" : 6
    "master1-3" : 11
```

**Helm releases on the cluster:**

| Release | Namespace | Chart | Status | Revision |
|---|---|---|---|---|
| tis | default | tis-2.69.0 | deployed | 57 |
| itspe-fast | default | itspe-fast-1.0.0 | deployed | 6 |
| predex | default | predex-1.0.0 | deployed | 4 |
| neptune-app | default | neptunev4-0.1.0 | **failed** | 2 |
| redis | redis | redis-20.11.4 | deployed | 4 |
| emqx | emqx | emqx-5.8.9 | deployed | 1 |
| rqlite | rqlite | rqlite-1.15.1 | deployed | 1 |
| eg (Envoy Gateway) | envoy-gateway-system | gateway-helm-v1.10.1 | deployed | 1 |
| keda | keda | keda-2.21.2 | deployed | 2 |
| alloy | alloy | alloy-1.17.0 | deployed | 3 |
| csi-driver-nfs | kube-system | csi-driver-nfs-4.13.6 | deployed | 3 |
| teleport-agent | teleport-agent | teleport-kube-agent-18.11.18 | deployed | 4 |
| portainer | portainer | portainer-239.1.0 | deployed | 1 |

---

## 9. How things run: the core logic, and where to watch it

The full architecture is in the [README](../README.md) (sections 2, 6, 7 and 10). This section
summarises each mechanism and shows **which k9s screen lets you see it happen**.

### 9.1 Traffic: from the LAN to a pod

```mermaid
flowchart LR
    lan["LAN clients<br/>and field devices"] --> mlb["MetalLB<br/>192.168.75.200"]
    mlb --> envoy["Envoy proxies x2<br/>Gateway tis-gateway"]
    envoy -->|":80, :8888"| web["tis-web"]
    envoy -->|":7000"| api["tis-api"]
    envoy -->|":50051 gRPC"| grpc["tis-api-grpc x4"]
    envoy -->|":50055 gRPC"| svc["services-api-grpc x4"]
    envoy -->|":1212"| vasd["vasd-receiver"]
    envoy -->|":8000"| fast["fast-api"]
    envoy -->|"TCP 1883, 8883,<br/>8083, 8084"| emqx["EMQX x3"]
    envoy -->|"TCP 65432"| gps["tis-platform GPS"]
    envoy -->|"TCP 5000"| osrm["osrm"]
```

| To check | k9s |
|---|---|
| Gateway has its IP and is serving | `:gtw`: `PROGRAMMED True`, address `192.168.75.200` |
| Routes exist | `:httproutes`, `:grpcroutes`, `:tcproutes` |
| Envoy proxies are up | `:po envoy-gateway-system` |
| A service has pods behind it | `:ep default`. An empty endpoint means no ready pod |

### 9.2 Data: from devices to the database

```mermaid
flowchart LR
    otu["Junction controllers,<br/>ATCC, VIDS, MET, NMS"] -->|"MQTT"| emqx["EMQX"]
    gpsd["GPS units"] -->|"TCP"| gl["gps-listner"]
    vasdd["Speed detectors"] -->|"HTTP"| vr["vasd-receiver"]
    emqx --> plat["tis-platform<br/>7 adapters"]
    emqx --> svc["services-api-grpc"]
    gl --> svc
    vr --> svc
    plat -->|"gRPC"| grpc["tis-api-grpc"]
    svc -->|"gRPC"| grpc
    grpc --> mysql[("MySQL on db1 :3308")]
    grpc --> redis[("Redis")]
    plat --> rq["RQ queues in Redis"]
    rq --> rqw["tis-platform-rq-worker x2<br/>tis-api-rq-worker"]
    web["tis-web"] -->|"REST"| api["tis-api"] -->|"gRPC"| grpc
```

| To check | k9s |
|---|---|
| Adapters running | `:po default /tis-platform`, then `Enter` to see all 7 containers |
| One adapter's logs | `Enter` on `tis-platform-0`, then `l` on the container |
| Redis up | `:po redis`; memory in the `MEM` column (about 7 GiB) |
| MQTT broker up | `:po emqx`: 3 pods |
| Queue workers busy | `:po default /rq-worker`, then `Shift-C` to sort by CPU |

### 9.3 Startup order

Pods wait for their dependencies using init containers. A pod in `Init:0/1` is waiting, not
broken.

```mermaid
flowchart LR
    grpc["tis-api-grpc"] -->|"waits for :50051"| api["tis-api"]
    api -->|"waits for /tis/docs"| svc["services-api-grpc"]
    api --> vr["vasd-receiver"]
    api --> plat["tis-platform"]
    api --> rq["RQ workers"]
    api --> fast["itspe-fast pods"]
    api --> predex["predex pods"]
```

To check: `:po default`. A pod stuck in `Init` means the pod it waits on isn't ready. Fix
tis-api-grpc first, then tis-api.

### 9.4 What makes a pod restart

```mermaid
flowchart TB
    cfg["Config changed in values.yaml<br/>or configs/*.ini"] -->|"checksum annotation"| tpl["Pod template changes"]
    img["New image tag<br/>tis-release.py"] --> tpl
    tok["restartedAt value<br/>forced restart"] -->|"tis/restarted-at annotation"| tpl
    tpl -->|"helm upgrade"| roll["Rolling update"]
    roll --> new["New pod starts,<br/>startup probe passes"]
    new --> ready["Readiness passes,<br/>added to Service endpoints"]
    ready --> old["Old pod removed,<br/>preStop sleep 10 s, then SIGTERM"]
    crash["Container exits<br/>or liveness fails"] -->|"kubelet"| restart["Same pod restarts in place,<br/>RESTARTS +1"]
    oom["Uses more memory than its limit"] -->|"OOMKilled"| restart
```

| To see | k9s |
|---|---|
| A rollout in progress | `:deploy default`: `UP-TO-DATE` and `AVAILABLE` catch up with `READY` |
| Old and new versions | `Enter` on a deployment, then `z` for ReplicaSets |
| Why a pod restarted | `d` on the pod: `Last State: Terminated, Reason: OOMKilled / Error` |
| Output before the crash | `p` on the pod |

### 9.5 Autoscaling

```mermaid
flowchart LR
    ms["metrics-server<br/>every 15 s"] --> hpa["HPA controller"]
    hpa -->|"memory over 90% of request"| up["Add pods,<br/>up to 8"]
    hpa -->|"memory under target"| down["Remove pods,<br/>down to 4"]
    up --> dep["tis-api-grpc,<br/>services-api-grpc"]
    down --> dep
```

To check: `:hpa`. When `REPLICAS` equals `MAXPODS` and the target is still over, the service
is at its limit.

### 9.6 Releases

```mermaid
sequenceDiagram
    actor Dev as Developer
    participant B as Build machine
    participant R as Registry :5000
    actor Ops as You on db1 (root)
    participant H as helm / tis-release.py
    participant K as Cluster (watch in k9s)
    Dev->>B: docker compose build
    B->>R: tis-push → vX.Y.Z
    Ops->>H: python3 scripts/tis-release.py --check
    H-->>Ops: what would change
    Ops->>H: python3 scripts/tis-release.py
    H->>K: helm upgrade --wait --rollback-on-failure
    Note over K: in k9s :deploy default, watch<br/>UP-TO-DATE / AVAILABLE
    alt all pods ready
        H-->>Ops: deployed
    else failure
        H->>K: roll back to the previous revision
    end
```

---

## 10. Managing everything from db1

Run these as root (`sudo su`) in `/home/sand-office-db1/tis-v3-release`. The full list is in
README section 15.

**Rule of thumb:** use **k9s to look and diagnose**, and **Helm to change** anything the charts
own. An edit made in k9s (`e`) to a Helm-managed object is overwritten by the next
`helm upgrade`.

| Task | In k9s | On the command line |
|---|---|---|
| See everything | `:pu`, `:po all`, `:no` | `kubectl get pods -A -o wide` |
| Release new versions | Watch `:deploy default` | `python3 scripts/tis-release.py --check`, then `python3 scripts/tis-release.py` |
| Apply chart or config changes | Watch `:deploy default` | `helm upgrade tis tis` |
| Restart one workload | `:deploy default`, select, `r` | `kubectl rollout restart deployment/tis-api-grpc` |
| Restart everything | Watch `:po default` | `helm upgrade tis tis --set restartedAt=$(date +%s) --wait --timeout 10m` |
| Release history | `:helm`, `Enter` on `tis` | `helm history tis` |
| Roll back | n/a (use Helm) | `helm rollback tis <revision>` |
| Which version is running | `d` on a deployment: `Image:` | `kubectl get pods -o custom-columns=POD:.metadata.name,IMAGE:.spec.containers[*].image` |
| Logs | `l`, or `p` for before the crash | `kubectl logs deploy/tis-api-grpc` |
| Logs history | n/a | Grafana `38.109.10.127:3000` (Loki) |
| Memory per pod | `:po`, `Shift-M` | `kubectl top pods -A --sort-by=memory` |
| Memory per node | `:no` | `kubectl top nodes` |
| Shell into a pod | `s` | `kubectl exec -it <pod> -- sh` |
| Reach a pod's port from db1 | `Shift-F` | `kubectl port-forward` |
| Gateway health | `:gtw`, `:httproutes` | `kubectl get gateway,httproute,grpcroute,tcproute -A` |
| Drain a node | **Don't, without the runbook** | `docs/microk8s-upgrade-plan.md` |
| MySQL | n/a (outside the cluster) | runs on db1 itself, port 3308 |

```mermaid
flowchart TB
    q{"What do you want to do?"}
    q -->|"Look, diagnose"| k9s["k9s --readonly"]
    q -->|"New image versions"| rel["scripts/tis-release.py"]
    q -->|"Change config, replicas,<br/>resources, routes"| vals["Edit tis/values.yaml,<br/>then helm upgrade tis tis"]
    q -->|"Quick restart of one app"| r["k9s r, or kubectl rollout restart"]
    q -->|"Undo a release"| rb["helm rollback tis REV,<br/>pin the tag in values.yaml"]
    q -->|"Node maintenance"| runbook["docs/microk8s-upgrade-plan.md"]
    rel --> watch["Watch in k9s :deploy default"]
    vals --> watch
    r --> watch
    rb --> watch
```

---

## 11. Troubleshooting with k9s

```mermaid
flowchart TB
    start["Something is wrong"] --> pu[":pu, then :po all, then ctrl-z"]
    pu --> st{"Pod status?"}
    st -->|"Pending"| pend["d: Events show why.<br/>Usually not enough memory on any node:<br/>check :no"]
    st -->|"Init:0/1"| init["Waiting for tis-api or tis-api-grpc.<br/>Fix those first"]
    st -->|"CrashLoopBackOff"| crash["p: logs before the crash.<br/>'Error 111 ... redis' means Redis is down:<br/>:po redis"]
    st -->|"ImagePullBackOff"| pull["d: wrong tag or registry unreachable"]
    st -->|"OOMKilled in d"| oom["Memory request or limit too low,<br/>or the node is full"]
    st -->|"Running but READY 0/1"| ready["Readiness probe failing:<br/>d for the probe, l for logs"]
    st -->|"All Running"| net{"Can users reach it?"}
    net -->|"No"| gw[":gtw PROGRAMMED?<br/>:ep default has IPs?<br/>:po envoy-gateway-system"]
    net -->|"Slow"| res[":po Shift-C / Shift-M,<br/>:hpa at max?, :no"]
```

| Symptom | Where to look in k9s |
|---|---|
| `RESTARTS` keeps rising | `p` for logs before the restart, `d` for `Last State` |
| Node `NotReady` | `:no`, then `d`. Memory pressure is the usual cause; see README section 15 |
| `n/a` in CPU and MEM columns | metrics-server: `:po kube-system /metrics`, then `l` |
| Helm release `failed` but pods fine | Run `helm upgrade tis tis` again (README section 15) |
| Pod stays on an old version | `d`, then `Image:`; `:rs` for leftover ReplicaSets |

---

## 12. Daily health check

Five minutes, in read-only mode:

1. `:pu`: everything counted, nothing in error.
2. `:no`: all 8 nodes `Ready`; memory well under 90% (watch worker4: Redis lives there).
3. `:po all`, then `ctrl-z`: no faulty pods. Then `Shift-S` to group by status.
4. `:po all`, sorted by `RESTARTS`: any count that grew since yesterday?
5. `:hpa`: no autoscaler stuck at its maximum.
6. `:gtw`: `PROGRAMMED True`.
7. `:helm`: no release `failed` or `pending-upgrade`.

---

## 13. Observations on 2026-12-22

Things seen while taking these screenshots that are worth a look:

| Observation | Seen in | Why it matters |
|---|---|---|
| Both `tis-platform-rq-worker` pods use about 2.9 CPU cores each, with no CPU request | `:po default /rq-worker` | They are most of the CPU on worker1 and worker3 (42% each). Either the queues are very busy or the workers spin while idle. Without a CPU request the scheduler doesn't account for them |
| `fast-api-worker` memory is 91% of its request, over the HPA target of 85%, but the HPA's maximum is 1 | `:hpa` | It can't scale out. Raise the request or the maximum, or accept it |
| `tis-api-grpc` and `services-api-grpc` are at 81% and 79% of their 90% memory target | `:hpa` | Close to scaling out; memory-based HPAs only scale up (README section 6.1) |
| Release `neptune-app` is `failed` (revision 2, from 2026-09-06) | `:helm` | Its pods may run, but Helm considers the last upgrade failed |
| `vasd-receiver` restarted 4 times and `tis-platform-0` once, shortly after the tis upgrade at 17:15 | `:po default` | Known: they exit when tis-api-grpc is briefly unavailable during a rollout (README section 6.1, suggestion 3) |
| No events in any namespace | `:ev all` | Events had expired. Use `d` on pods for recent history |

---

## 14. The k9s install on db1

| | |
|---|---|
| Version | v0.60.0 (released 2026-12-06), upgraded 2026-12-22 from v0.27.4 |
| Binary | `/usr/local/bin/k9s` (official GitHub release, SHA-256 checked) |
| Old version | snap `k9s` v0.27.4, still at `/snap/bin/k9s` as a fallback. Snap has no newer k9s, so don't use `snap refresh` to upgrade |
| PATH | `/usr/local/bin` comes before `/snap/bin`, so `k9s` runs v0.60.0 |
| Backup | `/root/k9s-upgrade-20261222/` (old `config.yml`, release files, raw screen captures) |
| Cluster support | Kubernetes v1.34.9 |

**Upgrading later:**

```bash
sudo su
V=v0.60.0                                   # set the new version
D=/root/k9s-upgrade-$(date +%Y%m%d); mkdir -p $D && cd $D
curl -fsSLO https://github.com/derailed/k9s/releases/download/$V/k9s_Linux_amd64.tar.gz
curl -fsSLO https://github.com/derailed/k9s/releases/download/$V/checksums.sha256
grep " k9s_Linux_amd64.tar.gz$" checksums.sha256 | sha256sum -c -
cp -a /usr/local/bin/k9s $D/k9s.previous    # for rollback
tar -xzf k9s_Linux_amd64.tar.gz k9s && install -m 0755 k9s /usr/local/bin/k9s
k9s version -s
```

**Rolling back:** `install -m 0755 $D/k9s.previous /usr/local/bin/k9s`, or delete
`/usr/local/bin/k9s` to fall back to the snap v0.27.4.

**Regenerating the screenshots:** run k9s inside a detached tmux session as root,
for example `tmux new-session -d -s shot -x 170 -y 42 "k9s --readonly"`. Send commands with
`tmux send-keys`, and capture each screen with `tmux capture-pane -e -p > NAME.ansi`. Then convert
the ANSI files to SVG with Python `rich` (`Text.from_ansi` and `Console.save_svg`) into
`docs/images/k9s/`. Don't capture Secret views or YAML, or logs that may contain credentials.
