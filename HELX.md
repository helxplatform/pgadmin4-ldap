# pgAdmin 4 for HeLx — thin-wrapper image

This repo builds the HeLx pgAdmin image as a **thin wrapper over the official
[`dpage/pgadmin4`](https://hub.docker.com/r/dpage/pgadmin4) image**. It does
**not** vendor the pgAdmin source. Following upstream is a one-line pin bump
with no merge conflicts.

This replaces the previous approach, which forked the entire pgAdmin source
tree (~5,500 files) and rebuilt it from Debian — making every upstream release
a large, conflict-prone merge.

## Why this is possible

The official image already provides everything the old fork rebuilt for:

- `/entrypoint.sh` — pgAdmin's own container entrypoint (our
  `root/start-pgadmin.sh` hands off to it)
- `/venv`, `/pgadmin4` — the app and its Python environment
- `/usr/local/pgsql-{13..18}/` — **PG client tools 13–18 already included**
  (this was UNCDSR-182's entire reason for the Debian fork)

So the wrapper adds only: a few security patches (`patches/`), the HeLx startup
overlay (`root/`), and system config (`root/etc/pgadmin/config_system.py`).

## Layout

```
config.env                      # THE PIN: BASE_IMAGE_TAG + UPSTREAM_TAG (lockstep)
Dockerfile                      # stage1: rebuild web bundle w/ JS patches
                                # stage2: official image + runtime patches + overlay
Makefile                        # make build / run / smoke / push
patches/                        # the only source changes (see patches/README.md)
  runtime/                      #   Python + Jinja — applied to /pgadmin4, no rebuild
  web/                          #   compiled JS — needs the stage1 webpack rebuild
root/                           # HeLx startup overlay (start.sh, start-pgadmin.sh, /helx)
  etc/pgadmin/config_system.py  # SERVER_MODE=False + HeLx security settings
.github/workflows/
  helx-build-push-image.yml     # build -> smoke test -> push to containers.renci.org
  check-upstream-pgadmin.yml    # weekly: new upstream release -> draft pin-bump PR
```

## Boot path

`/start.sh` (ENTRYPOINT) → runs `/helx/*.sh` → execs `/start-pgadmin.sh` →
clears stale saved tabs → `cd /pgadmin4 && /entrypoint.sh` (stock pgAdmin).
Runs under an arbitrary UID in group 0 (OpenShift restricted SCC); nothing
assumes the image's own user owns its files.

## Following upstream

`check-upstream-pgadmin.yml` runs weekly. When a newer `REL-X_Y` exists it:

1. clones the new tag and runs `git apply --check` on every patch,
2. bumps `BASE_IMAGE_TAG` + `UPSTREAM_TAG` in `config.env`,
3. opens a draft PR reporting, per patch, whether it still applies.

If every patch still applies, review is just confirming the build + smoke test
is green. If a patch no longer applies (upstream changed those lines, or made
the fix obsolete — as 9.19 did for desktop passexec), the PR says so by name;
refresh or drop it per `patches/README.md`. Either way it's a handful of small
files, never a source-tree merge.

## Build & verify locally

```sh
make build     # needs Docker + network (clones the pinned tag, runs yarn bundle)
make smoke     # starts the image and asserts it serves + the patches are in effect
make run       # interactive, on http://localhost:8080
```

## If the security patches land upstream

The `patches/web/` fixes are the only reason the webpack `web-builder` stage
exists. If pgadmin-org accepts them (they are plain XSS/CORS hardening), delete
that stage and its `COPY`, and the image becomes a pure overlay with no build —
just `FROM dpage/pgadmin4` + patches + `root/`. Upstreaming them is the
long-term way to dissolve this fork entirely.
