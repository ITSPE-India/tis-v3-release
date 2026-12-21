# MicroK8s upgrade plan: 1.34 → 1.35 → 1.36 (sand-office)

Runbook for moving the sand-office cluster from MicroK8s 1.34 (containerd 1.7) to 1.36 (containerd 2.2).
All facts below were checked on the live cluster on 2026-12-22.

## 1. Why and what changes

| | Today | After 1.35 | After 1.36 |
|---|---|---|---|
| Kubernetes | v1.34.9 (snap rev 9063, `1.34/stable`) | v1.35.x | v1.36.x |
| containerd | **1.7.29** (past upstream end of life, Sept 2026) | **2.1.x** | 2.2.x |

- **containerd is bundled in the MicroK8s snap.** Never install or upgrade containerd separately: an apt `containerd` would be a second, unused runtime.
- **The big change is the 1.34 → 1.35 step,** where containerd jumps from 1.7 to 2.1. 1.35 → 1.36 is a routine minor upgrade.
- **Never skip a minor version.** Do 1.35, let it run for at least a week, then do 1.36.

## 2. Current state and readiness

| Check | Result | Status |
|---|---|---|
| Snap auto-refresh | **Held on all 8 nodes** since 2026-12-22 (`snap list microk8s` shows `held`) | OK: no surprise upgrades |
| cgroup version | cgroup v2 on all nodes (Kubernetes 1.35 deprecates cgroup v1) | OK |
| containerd config | Default `containerd-template.toml` on every node, so MicroK8s migrates it to the containerd 2 format | OK |
| Registry config | `args/certs.d/*/hosts.toml` for 38.109.10.122:5000, 103.110.127.42:5000, docker.io and localhost:32000; containerd 2 still reads this format | OK, but test a pull after the first node |
| Deprecated APIs in use | Only core `v1/Endpoints` (deprecated, no removal scheduled) | OK |
| `gitRepo` volumes / `Service.spec.externalIPs` | None (1.36 disables the first and warns on the second) | OK |
| API server feature gates | `ListFromCacheSnapshot`, `SizeBasedListCostEstimate`, `DetectCacheInconsistency` set to `false` by **MicroK8s's own defaults** | **Check after the first master:** a gate that newer Kubernetes locks or removes stops the API server from starting |
| Platform charts | Envoy Gateway 1.10: tested on Kubernetes 1.34–1.37. KEDA 2.21: 1.34–1.36. Alloy, csi-driver-nfs, EMQX, Redis, rqlite: no version-specific APIs | OK |
| Certificates | All masters renewed 2026-12-22; earliest expiry 2027-12-10 | OK |
| Datastore | dqlite, 3 voters (master1–3), so quorum survives one master down | OK, one master at a time |
| Disk | worker2, worker3, worker4 at **82–84% used**. Kubelet image cleanup starts at 85% | **Free space first** (section 3) |
| Node revisions kept | 8791 and 9063 on every node (`snap revert` target) | OK |

### Capacity and downtime when draining each node

Memory requests at the time of checking (allocatable: masters 3.7 GiB, worker1–3 7.7 GiB, worker4 11.6 GiB, sumo-server 31.2 GiB):

| Node | Requests | Key pods | What happens when drained |
|---|---|---|---|
| master1–3 | 1–4% | DaemonSets, calico-kube-controllers (master2) | Nothing user-facing (masters are tainted) |
| worker2 | 49% | osrm (2Gi), metrics-server | Everything fits elsewhere. **No downtime expected: use it as the canary** |
| worker1 | 52% | fast-api-worker, emqx-1, coredns | Fits elsewhere. fast-api-worker restarts (its PDB allows 0) |
| worker3 | 56% | tis-api, tis-platform-0, tis-web-0, emqx-0, rqlite-0, coredns | Fits elsewhere. **tis-api, tis-web and tis-platform restart (1–2 min each). rqlite loses its data (persistence is off)** |
| sumo-server | 34% | predex, predex-worker (10 GiB) | predex-worker fits only here (taint plus size): **predex is down until the node is back** |
| worker4 | 88% | redis-master-0 (9 GiB), emqx-2, Portainer | **Redis fits nowhere else: Redis is down until worker4 is back, and tis-api-grpc crash-loops meanwhile.** Portainer's volume is on worker4's local disk, so Portainer is down too |

**PDBs that block a normal drain** (0 disruptions allowed): tis-api, tis-web, tis-platform, fast-api, fast-api-beat, fast-api-worker, fast-offline-atflo, predex, predex-beat, predex-worker, redis-master.
These are all single-replica workloads, so a restart is unavoidable anyway. The drain commands below fall back to `--disable-eviction` for them.
The lasting fix is `maxUnavailable: 1` on single-replica PDBs (README known issue #4).

## 3. Preparation (a few days before)

1. **Pick a window** (about 2.5 hours per minor version). Avoid 23:00 node time, when the nightly Calico restart cron runs on master1 (`cron-k8s-maintenance.yml`). Tell users that tis-api, tis-web, the platform adapters, predex and Redis will each have a short outage.
2. **Free disk on worker2, worker3 and worker4** (82–84% used). See what is using space with `sudo du -sh /var/snap/microk8s/common/var/lib/containerd /var/lib/snapd/snaps`. Remove unused images; kubelet starts its own image cleanup at 85% anyway.
3. **Read the MicroK8s release notes** for the target version, looking for flag removals, add-on changes and containerd notes:
   - [MicroK8s release notes](https://canonical.com/microk8s/docs/release-notes)
   - [MicroK8s 1.35 announcement](https://discuss.kubernetes.io/t/microk8s-1-35-released/33831)
   - [MicroK8s 1.36 announcement](https://discuss.kubernetes.io/t/microk8s-1-36-released/34646)
4. **Rehearse on one spare VM if possible.** Install 1.34 and refresh to 1.35, pull an image from `38.109.10.122:5000`, and check the API server's feature gates.
5. **Optional but recommended:** change the single-replica PDBs to `maxUnavailable: 1` in the charts, so drains don't need `--disable-eviction`.

## 4. Pre-flight on the day (db1, as root)

```bash
export KUBECONFIG=/root/.kube/config
kubectl get nodes                                   # all 8 Ready
kubectl get pods -A | grep -vE "Running|Completed"  # nothing unexpected
helm list -A | grep -v deployed                     # only neptune-app (already failed)
kubectl get apiservice | grep -v Local              # both metrics APIs True
kubectl get pods -A -o wide > /root/pre-upgrade-pods-$(date +%F).txt
for r in $(helm list -A -q); do ns=$(helm list -A -f "^$r\$" -o json | python3 -c 'import json,sys;print(json.load(sys.stdin)[0]["namespace"])'); helm get values "$r" -n "$ns" -o yaml > "/root/helm-values-$r-$(date +%F).yaml"; done
```

Back up the datastore. Run this on master1, then copy the file off the node (for example to db1):

```bash
sudo microk8s dbctl backup -o /root/dqlite-backup-$(date +%F).tar.gz
```

Also take a MySQL backup on db1. MySQL isn't touched by this upgrade, but it gives you a clean point to return to.

## 5. Upgrade the masters, one at a time

Order: **master1 → master2 → master3**. Wait until each master is fully healthy before starting the next.

From db1:

```bash
N=sand-office-master1
kubectl drain $N --ignore-daemonsets --delete-emptydir-data --timeout=180s
```

On the node (ssh itspe@192.168.75.10x via db1):

```bash
sudo snap refresh microk8s --channel=1.35/stable     # naming the snap works while it is held
sudo microk8s status --wait-ready --timeout 300
sudo journalctl -u snap.microk8s.daemon-kubelite --since "-10 min" | grep -iE "feature gate|unknown flag|error" | tail
grep feature-gates /var/snap/microk8s/current/args/kube-apiserver /snap/microk8s/current/default-args/kube-apiserver
snap list microk8s                                   # expect v1.35.x and "held"
sudo microk8s refresh-certs -c
```

If the API server doesn't start because of a feature gate, make the gates line in `/var/snap/microk8s/current/args/kube-apiserver` match the new `default-args/kube-apiserver`, then run `sudo snap restart microk8s.daemon-kubelite`. If it still fails, roll back (section 9).

From db1:

```bash
kubectl uncordon $N
kubectl get node $N -o custom-columns=V:.status.nodeInfo.kubeletVersion,CRI:.status.nodeInfo.containerRuntimeVersion
kubectl --server=https://192.168.75.10x:16443 --insecure-skip-tls-verify get --raw /apis/metrics.k8s.io/v1beta1/nodes | head -c 80
sudo microk8s kubectl get nodes        # on any master: all Ready
```

Also confirm all 3 datastore members are still listed: `cat /var/snap/microk8s/current/var/kubernetes/backend/cluster.yaml` on a master.

Wait about 10 minutes, then repeat for master2 and master3. Mixed 1.34/1.35 API servers during this phase are within Kubernetes's version-skew policy.

## 6. Upgrade the workers, one at a time

Order: **worker2 (canary) → worker1 → worker3 → sumo-server → worker4**. Masters must all be on the new version first, because a kubelet must never be newer than the API servers.

For each worker, from db1:

```bash
N=sand-office-worker2
kubectl drain $N --ignore-daemonsets --delete-emptydir-data --timeout=180s \
  || kubectl drain $N --ignore-daemonsets --delete-emptydir-data --disable-eviction --timeout=180s
```

The second command runs only if a 0-disruption PDB blocks the first. It deletes those single-replica pods directly.

On the node:

```bash
sudo snap refresh microk8s --channel=1.35/stable
sudo microk8s status --wait-ready --timeout 300
snap list microk8s
```

From db1:

```bash
kubectl uncordon $N
kubectl get pods -A -o wide | grep $N | grep -vE "Running|Completed"
```

**After the canary (worker2), stop and check containerd 2 properly before continuing:**

```bash
# image pull from the private registry, forced to download
kubectl run pulltest --image=38.109.10.122:5000/services-api:v3.95.1 --image-pull-policy=Always \
  --restart=Never --overrides='{"apiVersion":"v1","spec":{"nodeName":"sand-office-worker2"}}' --command -- true
kubectl get pod pulltest -w     # expect Completed (or the app's own exit), not ErrImagePull
kubectl delete pod pulltest
```

Then check NFS mounts and a pod on worker2 (`kubectl exec` into the osrm pod if it moved back), and `kubectl top node sand-office-worker2`.

**Node-specific notes:**
- **worker3:** tis-api, tis-web and tis-platform restart elsewhere. rqlite comes back empty, as on any restart today.
- **sumo-server:** predex is down from drain until uncordon. Do it outside predex working hours.
- **worker4 (last):** Redis is down from drain until uncordon, about 10–15 minutes including reloading 7 GiB. tis-api-grpc and the RQ workers will crash-loop and recover by themselves. After uncordon, Redis is scheduled back on worker4, the only node it fits on. Watch it with `kubectl -n redis get pods -w` and `kubectl -n redis logs redis-master-0 | tail`.

## 7. Verification after all nodes

```bash
kubectl get nodes -o custom-columns=N:.metadata.name,V:.status.nodeInfo.kubeletVersion,CRI:.status.nodeInfo.containerRuntimeVersion
kubectl get pods -A | grep -vE "Running|Completed"
helm list -A
kubectl get apiservice | grep -v Local
kubectl get hpa -A
kubectl get gateway,httproute,grpcroute,tcproute -A
curl -sI http://192.168.75.200/gui/html/index.html | head -1
curl -sI http://192.168.75.200:7000/tis/docs | head -1
```

Also check, by hand or in Grafana:
- Loki is still receiving `office_sand` logs.
- MQTT clients connect on port 1883.
- A full `tis-restart` completes in about 100 s.

Then:
- **Re-check the hold** on every node: `snap list microk8s` should still say `held`. If not, run `sudo snap refresh --hold microk8s`.
- **Update `microk8s_version`** in `ansible-playbook/group_vars/all.yml` (currently `1.34/stable`) so new nodes join on the same version.
- **Update the README** (section 4) with the new versions.

## 8. Second step: 1.35 → 1.36

After at least a week on 1.35 with no issues, repeat sections 4–7 with `--channel=1.36/stable` (containerd 2.2).
Before starting, re-check the 1.36 notes:
- `gitRepo` volumes are permanently disabled; none are used today.
- `Service.spec.externalIPs` now gives warnings; none are used today.
- Check the API server feature gates again.

## 9. Rollback

- **A worker, at any time:** drain it, then on the node run `sudo snap revert microk8s`. This returns to the previous revision and its data, which is 9063 for the first step. Then uncordon.
- **A master, only right after its own upgrade** and before the next master is upgraded: run `sudo snap revert microk8s` on that master. Once two or more masters run the new version, don't revert masters one by one, because the datastore has moved on. Fix forward instead.
- **Last resort, a whole-cluster outage:** `sudo microk8s dbctl restore <backup.tar.gz>` with the backup from section 4. Follow the MicroK8s documentation for HA restore.
- **Check the hold after any revert:** `snap list microk8s`.

## 10. Housekeeping found while preparing this plan (not needed for the upgrade)

- Seven orphaned `microk8s-hostpath` PVCs from an earlier install (2026-07-02) hold local disk and are used by no pod. Review them and delete them:
  - `default/redis-data-redis-master-0`
  - `default/redis-data-redis-replicas-0` to `-2`
  - `default/storage-rqlite-0`
  - `redis/redis-data-redis-replicas-0`
  - `rqlite/storage-rqlite-0`
- Portainer keeps its data on worker4's local disk. Move it to NFS if it should survive a worker4 rebuild.
- `private-registry-setup.yml` runs `microk8s stop` and `microk8s start` on all nodes at once. Add `serial: 1`.
- containerd also trusts a second registry, `103.110.127.42:5000`. Confirm it is still needed.
