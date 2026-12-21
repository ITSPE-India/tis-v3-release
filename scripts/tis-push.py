#!/usr/bin/env python3
"""Push a TIS image to the release registry under the next version tag.

Every push gets a new version tag that never changes again (vMAJOR.MINOR.PATCH), so the
cluster can tell exactly when an image is new. db1's tis-release picks up new minor and
patch versions; a new major version is only deployed when someone asks for it.

  tis-push tis-api                  push local tis-api:latest as the next patch (v3.95.1 -> v3.95.2)
  tis-push tis-api --minor          next minor  (v3.95.1 -> v3.96.0)
  tis-push tis-api --major          next major  (v3.95.1 -> v4.0.0)
  tis-push tis-api --version 4.3.0  an exact version (must be higher than the current highest)
  tis-push tis-api --source tis-api:my-build      push another local image
  tis-push tis-api --promote sand   give an image that is already in the registry (a tag or
                                    sha256 digest) a version tag, without pulling or rebuilding
  tis-push tis-api --dry-run        show what would happen
  tis-push tis-api --list           show the versions in the registry

Registry: $TIS_REGISTRY, default 38.109.10.122:5000 (plain HTTP).
"""
import argparse, fcntl, json, os, re, subprocess, sys, time, urllib.error, urllib.request

REGISTRY = os.environ.get("TIS_REGISTRY", "38.109.10.122:5000")
LOG = "/var/log/tis-push.log"
SEMVER = re.compile(r"^v?(\d+)\.(\d+)\.(\d+)$")
ACCEPT = ", ".join([
    "application/vnd.oci.image.index.v1+json",
    "application/vnd.docker.distribution.manifest.list.v2+json",
    "application/vnd.oci.image.manifest.v1+json",
    "application/vnd.docker.distribution.manifest.v2+json",
])


def die(msg, code=1):
    print(f"tis-push: {msg}", file=sys.stderr)
    sys.exit(code)


def registry(method, path, body=None, headers=None):
    req = urllib.request.Request(f"http://{REGISTRY}{path}", data=body, method=method, headers=headers or {})
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return r.status, dict(r.headers), r.read()
    except urllib.error.HTTPError as e:
        return e.code, dict(e.headers), e.read()
    except OSError as e:
        die(f"cannot reach the registry {REGISTRY}: {e}")


def versions(image):
    status, _, body = registry("GET", f"/v2/{image}/tags/list")
    if status == 404:
        return {}
    if status != 200:
        die(f"listing tags of {image} failed: HTTP {status}")
    tags = json.loads(body).get("tags") or []
    return {tuple(map(int, SEMVER.match(t).groups())): t for t in tags if SEMVER.match(t)}


def tag_exists(image, tag):
    status, _, _ = registry("HEAD", f"/v2/{image}/manifests/{tag}", headers={"Accept": ACCEPT})
    return status == 200


def next_version(current, args):
    if args.version:
        m = SEMVER.match(args.version) or die(f"--version {args.version} is not MAJOR.MINOR.PATCH")
        new = tuple(map(int, m.groups()))
        if current and new <= current:
            die(f"--version {args.version} is not higher than the current highest v{'.'.join(map(str, current))}")
        return new
    if not current:
        die("the registry has no version of this image yet: give the first one with --version X.Y.Z")
    ma, mi, pa = current
    if args.major:
        return (ma + 1, 0, 0)
    if args.minor:
        return (ma, mi + 1, 0)
    return (ma, mi, pa + 1)


def log(line):
    stamp = time.strftime("%Y-%m-%d %H:%M:%S")
    try:
        with open(LOG, "a") as f:
            f.write(f"{stamp} {line}\n")
    except OSError:
        pass


def push_local(image, source, tag):
    target = f"{REGISTRY}/{image}:{tag}"
    found = subprocess.run(["docker", "image", "inspect", source], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    if found.returncode != 0:
        die(f"local image {source} not found (build it first, or pass --source)")
    subprocess.run(["docker", "tag", source, target], check=True)
    out = subprocess.run(["docker", "push", target], capture_output=True, text=True)
    sys.stdout.write(out.stdout[-2000:])
    if out.returncode != 0:
        sys.stderr.write(out.stderr[-2000:])
        die(f"docker push {target} failed")


def promote(image, ref, tag):
    status, headers, body = registry("GET", f"/v2/{image}/manifests/{ref}", headers={"Accept": ACCEPT})
    if status != 200:
        die(f"{image}:{ref} not found in the registry (HTTP {status})")
    ctype = headers.get("Content-Type") or headers.get("content-type")
    status, _, err = registry("PUT", f"/v2/{image}/manifests/{tag}", body=body, headers={"Content-Type": ctype})
    if status not in (200, 201):
        die(f"tagging {image}:{ref} as {tag} failed: HTTP {status} {err[:300]!r}")


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("image", help="repository name in the registry, e.g. tis-api")
    bump = p.add_mutually_exclusive_group()
    bump.add_argument("--minor", action="store_true", help="bump the minor version")
    bump.add_argument("--major", action="store_true", help="bump the major version")
    bump.add_argument("--version", help="exact version, e.g. 4.3.0")
    src = p.add_mutually_exclusive_group()
    src.add_argument("--source", help="local image to push (default: IMAGE:latest)")
    src.add_argument("--promote", metavar="TAG_OR_DIGEST", help="version an image already in the registry")
    p.add_argument("--dry-run", action="store_true")
    p.add_argument("--list", action="store_true", help="list the versions in the registry and exit")
    args = p.parse_args()
    image = args.image.split("/")[-1].split(":")[0]

    lock = open(f"/tmp/tis-push-{image}.lock", "w")
    fcntl.flock(lock, fcntl.LOCK_EX)          # two pushes of one image never get the same version

    known = versions(image)
    if args.list:
        for v in sorted(known):
            print(known[v])
        return
    current = max(known) if known else None
    new = next_version(current, args)
    tag = "v" + ".".join(map(str, new))
    if new in known or tag_exists(image, tag):   # also catches 3.95.2 pushed without the "v"
        die(f"{image}:{tag} already exists; versions are never overwritten")
    if not args.promote:
        source = args.source or f"{image}:latest"
        found = subprocess.run(["docker", "image", "inspect", source], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        if found.returncode != 0:
            die(f"local image {source} not found (build it first, or pass --source)")
    what = f"registry {image}:{args.promote}" if args.promote else f"local {args.source or image + ':latest'}"
    print(f"{image}: {known.get(current, 'none')} -> {tag}   (from {what})")
    if args.dry_run:
        print("dry run: nothing pushed")
        return

    if args.promote:
        promote(image, args.promote, tag)
    else:
        push_local(image, args.source or f"{image}:latest", tag)

    status, headers, _ = registry("HEAD", f"/v2/{image}/manifests/{tag}", headers={"Accept": ACCEPT})
    if status != 200:
        die(f"{image}:{tag} is not in the registry after the push")
    digest = headers.get("Docker-Content-Digest") or headers.get("docker-content-digest")
    log(f"{image}:{tag} {digest} from {what} by {os.environ.get('SUDO_USER') or os.environ.get('USER', '?')}")
    print(f"pushed {REGISTRY}/{image}:{tag}  {digest}")


if __name__ == "__main__":
    main()
