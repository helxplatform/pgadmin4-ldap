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

.PHONY: build run smoke push print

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
	echo "--- PG client tools 13-18 present (from the base image) ---"; \
	for v in 13 14 15 16 17 18; do \
	  docker exec $$cid /usr/local/pgsql-$$v/psql --version >/dev/null \
	    || { echo "FAIL: psql $$v missing"; exit 1; }; \
	done; \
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

push:
	@for tag in $(VERSION) $(VERSION)-$$(git rev-parse --short HEAD); do \
	  echo "pushing $(REMOTE):$$tag"; \
	  docker tag $(IMAGE) $(REMOTE):$$tag; \
	  docker push $(REMOTE):$$tag; \
	done

print:
	@echo "IMAGE=$(IMAGE) BASE=$(BASE_IMAGE):$(BASE_IMAGE_TAG) UPSTREAM=$(UPSTREAM_TAG) VERSION=$(VERSION)"
