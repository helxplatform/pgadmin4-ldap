# HeLx patches

These are the *only* source-level changes this repo makes to upstream pgAdmin.
Everything else HeLx needs is config (`root/etc/pgadmin/config_system.py`) or
the startup overlay (`root/`). There is no vendored source — the `Dockerfile`
applies these on top of the official `dpage/pgadmin4` image and a freshly
fetched copy of the pinned release.

Each patch is a `git diff` against a pinned upstream tag. It targets a few
lines; if upstream changes those lines in a later release, the patch stops
applying and the `Check-Upstream-pgAdmin` workflow flags it **by name** in the
bump PR. That is the whole point: a refresh signal on a handful of small files,
never a 5,500-file merge.

## `patches/runtime/` — applied onto the image's `/pgadmin4` (no rebuild)

pgAdmin runs its Python and renders its Jinja templates from source in the
image, so these take effect by file replacement (`patch -p2 -d /pgadmin4`).

| Patch | What it does | Why |
|---|---|---|
| `10-socketio-cors.patch` | `socketio.init_app(... cors_allowed_origins=config.SOCKETIO_CORS_ALLOWED_ORIGINS)` instead of hard-coded `"*"` | Upstream lets *any* origin open Socket.IO connections (PSQL terminal, ERD, Schema Diff). The value is set to `None` in `config_system.py`. |
| `20-sqleditor-tojson.patch` | template `{{ params\|tojson }}` (not `\|safe`) + pass a dict, not `json.dumps` | XSS: `\|safe` emits unescaped data into a script context |
| `21-psql-tojson.patch` | same, PSQL tool | same |
| `22-erd-tojson.patch` | same, ERD tool | same |
| `23-schemadiff-tojson.patch` | same, Schema Diff tool | same |
| `30-disable-passexec.patch` | `PasswordExec.get()` raises in **all** modes | Free-text "Password exec command" is arbitrary shell execution. Upstream blocks it only in server mode, leaving it enabled in desktop mode — which is how HeLx runs pgAdmin, and a server definition carrying one can be imported from a shared directory. |

## `patches/web/` — applied before `yarn bundle` (needs a rebuild)

These live in compiled JS, which the official image ships pre-bundled, so they
require webpack to re-run over the pinned source (Dockerfile stage
`web-builder`). This is the only reason that build stage exists.

| Patch | What it does | Why |
|---|---|---|
| `40-partition-escape.patch` | `_.escape(state.partition_scheme)` in the partition-note field | XSS: partition scheme rendered unescaped |
| `41-table-escape.patch` | same, table UI | same |

## Settings moved out of a patch

Upstream's `web/config.py` is high-churn, so HeLx settings live in
`root/etc/pgadmin/config_system.py` instead of patching it:
`SOCKETIO_CORS_ALLOWED_ORIGINS = None` and `CROSS_ORIGIN_OPENER_POLICY =
"unsafe-none"`. `evaluate_config.py` folds `config_system.py` into the config
namespace, so these are visible as `config.<NAME>` at runtime.

## Note on passexec across the 9.19 refactor

pgAdmin 9.19 refactored password-exec: `ENABLE_SERVER_PASS_EXEC_CMD` is
deprecated, a `SERVER_PASSEXEC_COMMANDS` allowlist was added, and `passexec.py`
now blocks free-text commands only in `SERVER_MODE` — leaving them **enabled in
desktop mode**, which is how HeLx runs pgAdmin. The fork's original multi-file
passexec patch targeted the pre-9.19 code and no longer applies. Rather than
force-port it, `30-disable-passexec.patch` re-expresses the *intent* — disable
free-text shell execution in all modes — as a single change to `get()`. If you
instead need passexec for specific servers, use upstream's
`SERVER_PASSEXEC_COMMANDS` allowlist via `config_system.py` and drop this patch.

## Refreshing a patch after an upstream bump

```sh
git clone --depth 1 --branch REL-X_Y https://github.com/pgadmin-org/pgadmin4 /tmp/up
git -C /tmp/up apply --check "$PWD/patches/runtime/NN-name.patch"   # see if it still applies
# if not: apply with fuzz, re-make the edit, then regenerate:
patch -p1 -F3 -d /tmp/up < patches/runtime/NN-name.patch
git -C /tmp/up diff -- <file(s)> > patches/runtime/NN-name.patch
```
