# Releasing TIS images

Every image push gets its own version tag, and tags are never overwritten. Use `vMAJOR.MINOR.PATCH`.

| Where | Command | What it does |
|---|---|---|
| Build machine | `tis-push tis-api` | Pushes local `tis-api:latest` as the next patch version (`--minor`, `--major`, `--version X.Y.Z` for others) |
| Build machine | `tis-push tis-api --promote sand` | Gives an image that is already in the registry a version tag |
| db1 (root) | `scripts/tis-release.py --check` | Shows which services have a newer minor/patch version in the registry |
| db1 (root) | `scripts/tis-release.py` | Writes the new tags into `tis/values.yaml` and runs `helm upgrade --wait --rollback-on-failure`. Only the workloads using a changed image restart, and only they download it |

- A new **major** version is never released automatically: `scripts/tis-release.py --allow-major`.
- **Hold** a service: add `autoRelease: false` under it in `tis/values.yaml`.
- **Roll back:** run `helm rollback tis <revision>`. Then put the old tag in `values.yaml` with `autoRelease: false`, or the next run releases the newest version again.
- **Automatic releases:** install `systemd/tis-release.timer` (instructions inside it).

## Build machine
- `tis-push.py` is installed as `/usr/local/bin/tis-push`.
- `docker-cleanup` is installed in `/usr/local/bin`. It frees disk without deleting the build cache.
- **Never run `docker system prune -a` there.** It deletes the build cache, so every release re-downloads the ~200 MB dependency layers to every node. Root's `.bashrc` blocks it.
