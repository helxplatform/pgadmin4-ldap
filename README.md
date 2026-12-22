# pgadmin4-ldap (HeLx)

HeLx's pgAdmin 4 image, built as a **thin wrapper over the official
[`dpage/pgadmin4`](https://hub.docker.com/r/dpage/pgadmin4) image** — not a fork
of the pgAdmin source. Following upstream is a one-line version bump with no
merge conflicts.

- **Architecture & how to follow upstream:** [HELX.md](HELX.md)
- **The only source changes we carry (security patches):** [patches/README.md](patches/README.md)
- **Version pin:** [`config.env`](config.env) (`BASE_IMAGE_TAG` + `UPSTREAM_TAG`)

## Build

```sh
make build    # build from the pinned upstream (needs Docker + network)
make smoke    # start the image and assert it serves + the patches are in effect
make run      # run locally on http://localhost:8080
make status   # pinned vs newest upstream + patch health (the update pane, locally)
```

## What this image adds to `dpage/pgadmin4`

- Security patches: Socket.IO CORS lockdown, `|tojson` XSS fixes, partition-note
  escaping, and disabling free-text password-exec (arbitrary shell execution).
- The HeLx startup overlay (`root/`): arbitrary-UID / OpenShift support and the
  `/helx/*.sh` init convention.
- Desktop-mode system config (`root/etc/pgadmin/config_system.py`).

LDAP is **not** in this image: pgAdmin's own LDAP login is a built-in,
config-driven capability of the base image, and OS-level LDAP (NSS) is handled
by a **sidecar**, not baked in here.

## CI

- `HeLx-Build-Push-Image` — build → smoke test → push to `containers.renci.org`.
- `Check-Upstream-pgAdmin` — weekly (or on demand). Every run renders an update
  **status pane** in the Actions run summary (pinned vs newest upstream, how far
  behind, and per-patch health against the pin). When upstream is newer it also
  opens a draft PR bumping the pin and reports whether each patch still applies
  to the new release. `make status` prints the same pane locally.

Licensed under the PostgreSQL Licence (see [LICENSE](LICENSE)); pgAdmin is a
trademark of the pgAdmin Development Team.
