#!/usr/bin/env python3
"""Release new minor and patch versions of the TIS images to the cluster.

For every service in tis/values.yaml whose image has a version tag (vMAJOR.MINOR.PATCH), ask
the release registry for a newer version with the same MAJOR number. If one exists, write it
into values.yaml and run `helm upgrade`: only the workloads that use that image restart, and
only they download it. With nothing new, nothing is touched.

  tis-release                  release whatever is new
  tis-release --check          only show what would be released
  tis-release --allow-major    also take a new MAJOR version (never done automatically)
  tis-release --only tisApiGrpc servicesApi     limit to these services (keys under `services:`)

Hold a service on its current version: add `autoRelease: false` under it in values.yaml.
Roll back: `helm rollback tis <revision>`, then put the old tag in values.yaml and set
`autoRelease: false` until the fix is released, or the next run releases the newest again.

If the rollout fails (pods not ready within 10 minutes), Helm rolls the release back and
values.yaml is restored. Run as root on db1. Log: /var/log/tis-release.log
"""
import argparse, fcntl, json, os, re, shutil, subprocess, sys, time, urllib.request

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CHART = os.path.join(REPO, "tis")
VALUES = os.path.join(CHART, "values.yaml")
RELEASE, NAMESPACE = "tis", "default"
LOG = "/var/log/tis-release.log"
SEMVER = re.compile(r"^v?(\d+)\.(\d+)\.(\d+)$")
os.environ.setdefault("KUBECONFIG", "/root/.kube/config")
os.environ["PATH"] += ":/usr/local/bin:/snap/bin"


def log(msg):
    line = f"{time.strftime('%Y-%m-%d %H:%M:%S')} {msg}"
    print(line, flush=True)
    try:
        with open(LOG, "a") as f:
            f.write(line + "\n")
    except OSError:
        pass


def semver(tag):
    m = SEMVER.match(tag)
    return tuple(map(int, m.groups())) if m else None


def newest(tags, current, allow_major):
    """Highest version tag above `current`; same MAJOR unless allow_major. None if nothing newer."""
    best = None
    for t in tags:
        v = semver(t)
        if v and v > current and (allow_major or v[0] == current[0]) and (best is None or v > semver(best)):
            best = t
    return best


def registry_tags(registry, repo):
    with urllib.request.urlopen(f"http://{registry}/v2/{repo}/tags/list", timeout=20) as r:
        return json.load(r).get("tags") or []


def set_image(text, key, old, new):
    """Replace `image: old` with `image: new` inside services.<key> only; comments are left alone."""
    lines = text.split("\n")
    top = next((i for i, l in enumerate(lines) if re.fullmatch(r"services:\s*", l)), None)
    if top is None:
        raise ValueError("no top-level `services:` in values.yaml")
    start = None
    for i in range(top + 1, len(lines)):
        if re.match(r"^[A-Za-z_]", lines[i]):
            break                                                    # end of the services: section
        if re.fullmatch(rf"  {re.escape(key)}:\s*", lines[i]):
            start = i
            break
    if start is None:
        raise ValueError(f"services.{key} not found in values.yaml")
    hits = []
    for i in range(start + 1, len(lines)):
        l = lines[i]
        if l.strip() and not l.lstrip().startswith("#") and len(l) - len(l.lstrip()) <= 2:
            break                                                    # next service / top-level key
        m = re.match(r"^(\s+image:\s*)(\S+)(.*)$", l)
        if m and m.group(2).strip("\"'") == old:
            lines[i] = m.group(1) + new + m.group(3)
            hits.append(i)
    if len(hits) != 1:
        raise ValueError(f"expected one `image: {old}` under services.{key}, found {len(hits)}")
    return "\n".join(lines)


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--check", action="store_true", help="only show what would be released")
    p.add_argument("--allow-major", action="store_true", help="also take a new MAJOR version")
    p.add_argument("--only", nargs="+", metavar="SERVICE", help="limit to these keys under services:")
    p.add_argument("--timeout", default="10m", help="how long Helm waits for the rollout (default 10m)")
    args = p.parse_args()

    lock = open("/run/lock/tis-release.lock", "w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        print("another tis-release is running; not starting a second one")
        return 0

    import yaml
    text = open(VALUES).read()
    values = yaml.safe_load(text)
    reg = values["registy"]

    plan, errors = [], 0
    for key, svc in (values.get("services") or {}).items():
        if args.only and key not in args.only:
            continue
        image = (svc or {}).get("image") if isinstance(svc, dict) else None
        if not image or ":" not in image or "/" in image:
            continue                                     # no image, or not from our registry
        repo, tag = image.rsplit(":", 1)
        current = semver(tag)
        if not current:
            print(f"  {key:16s} {image:40s} not a version tag: skipped")
            continue
        if svc.get("autoRelease") is False:
            print(f"  {key:16s} {image:40s} on hold (autoRelease: false)")
            continue
        try:
            tags = registry_tags(reg, repo)
        except Exception as e:
            log(f"ERROR {key}: cannot list {reg}/{repo}: {e}")
            errors += 1
            continue
        new = newest(tags, current, args.allow_major)
        major = newest(tags, current, True)
        note = f"   (newer MAJOR {major} waiting: use --allow-major)" if major and major != new and not args.allow_major else ""
        if new:
            plan.append((key, image, f"{repo}:{new}"))
            print(f"  {key:16s} {image:40s} -> {new}{note}")
        else:
            print(f"  {key:16s} {image:40s} up to date{note}")

    if not plan:
        print("nothing new to release")
        return 1 if errors else 0
    if args.check:
        print("check only: nothing changed")
        return 0

    # A user-supplied services.<key>.image (from an old `--set`) would silently override values.yaml.
    supplied = json.loads(subprocess.run(["helm", "get", "values", RELEASE, "-n", NAMESPACE, "-o", "json"],
                                         check=True, capture_output=True, text=True).stdout or "{}") or {}
    pinned = [k for k, v in (supplied.get("services") or {}).items() if isinstance(v, dict) and "image" in v]
    if pinned:
        log(f"ERROR the release has --set image overrides for {pinned}; values.yaml would be ignored. "
            f"Remove them first (helm upgrade {RELEASE} tis --reset-values ...).")
        return 1

    new_text = text
    for key, old, new in plan:
        new_text = set_image(new_text, key, old, new)
    backup = VALUES + ".before-release"
    shutil.copy2(VALUES, backup)
    with open(VALUES, "w") as f:
        f.write(new_text)

    summary = ", ".join(f"{old} -> {new.rsplit(':', 1)[1]}" for _, old, new in plan)
    log(f"releasing {summary}")
    t0 = time.time()
    run = subprocess.run(["helm", "upgrade", RELEASE, CHART, "-n", NAMESPACE, "--wait", "--timeout", args.timeout,
                          "--rollback-on-failure"], capture_output=True, text=True)
    if run.returncode != 0:
        shutil.copy2(backup, VALUES)
        log(f"FAILED after {time.time() - t0:.0f}s, Helm rolled the release back and values.yaml was restored: "
            f"{(run.stderr or run.stdout).strip()[-600:]}")
        return 2
    rev = re.search(r"REVISION: (\d+)", run.stdout)
    log(f"released {summary} in {time.time() - t0:.0f}s (helm revision {rev.group(1) if rev else '?'})")
    os.remove(backup)
    return 0


if __name__ == "__main__":
    sys.exit(main())
