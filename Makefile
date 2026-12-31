# HeLx pgAdmin thin-wrapper build tooling.
#
#   make build   # build the HeLx image from the pinned upstream (config.env)
#   make run     # run it locally under an arbitrary UID, as HeLx does
#   make smoke   # start the built image and assert it actually serves
#   make push    # tag + push to the registry (CI uses this)
#
# CI and a developer's machine run the same commands, so a green `make smoke`
# locally means the same check CI runs.

include config.env
export

IMAGE      ?= $(APP_NAME)
REMOTE     ?= $(IMAGE_REPO)/$(APP_NAME)

# The published version mirrors upstream pgAdmin: v<BASE_IMAGE_TAG>.<WRAPPER_PATCH>
# (see config.env). Derived here so there is a single source of truth that both
# `make push` and CI tag from -- the X.Y half can never drift from the pin.
VERSION    := v$(BASE_IMAGE_TAG).$(WRAPPER_PATCH)

.PHONY: build run smoke smoke-rofs push print status version

build:
	docker build \
	  --build-arg BASE_IMAGE=$(BASE_IMAGE) \
	  --build-arg BASE_IMAGE_TAG=$(BASE_IMAGE_TAG) \
	  --build-arg UPSTREAM_TAG=$(UPSTREAM_TAG) \
	  --build-arg NODE_IMAGE=$(NODE_IMAGE) \
	  --platform $(PLATFORM) \
	  -t $(IMAGE) .

run:
	docker run --rm -it -u $(UID):$(GID) -p $(HOST_PORT):$(CONTAINER_PORT) \
	  -e NB_PREFIX=/ $(IMAGE)

# A build that produces an image which cannot serve itself is not a success.
smoke:
	@set -eu; \
	cid=$$(docker run -d --rm -u $(UID):$(GID) -p $(HOST_PORT):$(CONTAINER_PORT) \
	        -e NB_PREFIX=/ $(IMAGE)); \
	trap "docker rm -f $$cid >/dev/null 2>&1 || true" EXIT; \
	echo "--- waiting for pgAdmin to answer ---"; \
	ok=0; code=000; \
	for i in $$(seq 1 120); do \
	  code=$$(curl -s -o /dev/null -w '%{http_code}' "http://localhost:$(HOST_PORT)/misc/ping" || true); \
	  if [ -n "$$code" ] && [ "$$code" != "000" ]; then ok=1; break; fi; \
	  sleep 2; \
	done; \
	docker logs $$cid 2>&1 | tail -20; \
	[ $$ok -eq 1 ] || { echo "FAIL: pgAdmin did not come up (last code $$code)"; exit 1; }; \
	echo "--- pgAdmin responding on /misc/ping (HTTP $$code) ---"; \
	echo "--- PG client tools present and runnable (from the base image) ---"; \
	vers=$$(docker exec $$cid sh -c 'ls -d /usr/local/pgsql-*/ 2>/dev/null' \
	         | sed 's#.*/pgsql-##; s#/##' | sort -n); \
	[ -n "$$vers" ] || { echo "FAIL: no PG client tools found"; exit 1; }; \
	n=0; \
	for v in $$vers; do \
	  docker exec $$cid /usr/local/pgsql-$$v/psql --version >/dev/null \
	    || { echo "FAIL: psql $$v present but not runnable"; exit 1; }; \
	  n=$$((n+1)); \
	done; \
	[ $$n -ge 4 ] || { echo "FAIL: only $$n PG client tool(s), expected >= 4"; exit 1; }; \
	echo "    found: $$(echo $$vers | tr '\n' ' ')($$n versions)"; \
	echo "--- socket.io CORS is NOT wildcard (HeLx hardening in effect) ---"; \
	docker exec $$cid /venv/bin/python3 -c \
	  "import sys; sys.path.insert(0,'/pgadmin4'); import config; \
	   v=getattr(config,'SOCKETIO_CORS_ALLOWED_ORIGINS','MISSING'); \
	   print('SOCKETIO_CORS_ALLOWED_ORIGINS =', repr(v)); \
	   sys.exit(0 if v is None else 1)"; \
	echo "--- sqleditor template uses |tojson, not |safe (XSS fix in image) ---"; \
	docker exec $$cid grep -q 'params|tojson' \
	  /pgadmin4/pgadmin/tools/sqleditor/templates/sqleditor/index.html; \
	echo "--- free-text passexec disabled in all modes (HeLx hardening) ---"; \
	docker exec $$cid grep -q 'Password exec command is disabled' \
	  /pgadmin4/pgadmin/utils/passexec.py; \
	echo "(the two JS XSS patches are gated by git apply in the web-builder stage)"; \
	echo "SMOKE OK"

# Prove the image actually RUNS under the HeLx read-only-rootfs hardening. The
# plain `smoke` above uses a writable root and so cannot catch a regression that
# only breaks under readOnlyRootFilesystem (e.g. a script that writes to / at
# runtime). This mirrors the helx-apps app-spec: read-only root, the writable
# emptyDirs as tmpfs, an arbitrary non-default $USER (whose /home does not exist
# and cannot be created), and the data dir pointed at the writable mount.
smoke-rofs:
	@set -eu; \
	cid=$$(docker run -d --read-only \
	        --tmpfs /tmp --tmpfs /var/lib/pgadmin --tmpfs /pgadmin-distro-config \
	        -u $(UID):$(GID) -p $(HOST_PORT):$(CONTAINER_PORT) \
	        -e NB_PREFIX=/ -e USER=rofsprobe -e CURRENT_UID=$(UID) \
	        -e PGADMIN_CONFIG_DATA_DIR=/var/lib/pgadmin \
	        -e PGADMIN_CUSTOM_CONFIG_DISTRO_FILE=/pgadmin-distro-config/config_distro.py \
	        -e PGADMIN_DISABLE_POSTFIX=1 \
	        $(IMAGE)); \
	trap "docker rm -f $$cid >/dev/null 2>&1 || true" EXIT; \
	echo "--- read-only-root smoke: image must serve under readOnlyRootFilesystem ---"; \
	ok=0; code=000; \
	for i in $$(seq 1 120); do \
	  code=$$(curl -s -o /dev/null -w '%{http_code}' "http://localhost:$(HOST_PORT)/misc/ping" || true); \
	  if [ "$$code" = "200" ]; then ok=1; break; fi; \
	  if [ "$$(docker inspect -f '{{.State.Running}}' $$cid 2>/dev/null)" != "true" ]; then \
	    echo "FAIL: container exited under read-only root"; docker logs $$cid 2>&1 | tail -30; exit 1; fi; \
	  sleep 2; \
	done; \
	docker logs $$cid 2>&1 | tail -6; \
	[ $$ok -eq 1 ] || { echo "FAIL: pgAdmin did not serve under read-only root (last code $$code)"; exit 1; }; \
	echo "--- read-only-root smoke OK (HTTP 200 under readOnlyRootFilesystem + non-default USER) ---"

push:
	@for tag in $(VERSION) $(VERSION)-$$(git rev-parse --short HEAD); do \
	  echo "pushing $(REMOTE):$$tag"; \
	  docker tag $(IMAGE) $(REMOTE):$$tag; \
	  docker push $(REMOTE):$$tag; \
	done

print:
	@echo "IMAGE=$(IMAGE) BASE=$(BASE_IMAGE):$(BASE_IMAGE_TAG) UPSTREAM=$(UPSTREAM_TAG) VERSION=$(VERSION)"

# The derived image version (v<BASE_IMAGE_TAG>.<WRAPPER_PATCH>). CI tags from
# this so the registry tag and `make push` can never disagree.
version:
	@echo "$(VERSION)"

# Local mirror of the Check-Upstream-pgAdmin "management pane": pinned vs newest
# upstream release, how far behind, and whether every patch still applies to the
# pin we ship. Needs git + network (shallow-clones the pinned tag to check).
status:
	@set -eu; \
	cur_tag="$(UPSTREAM_TAG)"; \
	cur="$$(echo "$$cur_tag" | sed 's/^REL-//; s/_/./')"; \
	all="$$(git ls-remote --tags https://github.com/pgadmin-org/pgadmin4.git 'REL-*' \
	       | grep -oE 'REL-[0-9]+_[0-9]+$$' | sed 's/^REL-//; s/_/./' \
	       | sort -t. -k1,1n -k2,2n -u)"; \
	up="$$(echo "$$all" | tail -1)"; \
	cmaj="$${cur%%.*}"; cmin="$${cur##*.}"; \
	behind="$$(echo "$$all" | awk -F. -v a="$$cmaj" -v b="$$cmin" '($$1>a)||($$1==a&&$$2>b){n++} END{print n+0}')"; \
	state="up to date"; [ "$$behind" != "0" ] && state="UPDATE AVAILABLE"; \
	echo "pgAdmin update status -- $$state"; \
	echo "  pinned (this image): $$cur  ($$cur_tag)"; \
	echo "  newest upstream:     $$up  (REL-$$(echo $$up | tr . _))"; \
	echo "  behind by:           $$behind release(s)"; \
	echo "patch health vs $$cur_tag:"; \
	tmp="$$(mktemp -d)"; \
	git clone --depth 1 --branch "$$cur_tag" https://github.com/pgadmin-org/pgadmin4.git "$$tmp/src" >/dev/null 2>&1; \
	ok=0; total=0; \
	for p in patches/runtime/*.patch patches/web/*.patch; do \
	  total=$$((total+1)); \
	  if git -C "$$tmp/src" apply --check "$(CURDIR)/$$p" >/dev/null 2>&1; then \
	    echo "  OK  $$p"; ok=$$((ok+1)); \
	  else \
	    echo "  XX  $$p  (does not apply)"; \
	  fi; \
	done; \
	rm -rf "$$tmp"; \
	echo "  => $$ok/$$total patches apply"
