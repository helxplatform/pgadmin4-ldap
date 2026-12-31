# syntax=docker/dockerfile:1
#
# HeLx image for pgAdmin 4 -- a THIN wrapper over the official dpage/pgadmin4
# image. The upstream application is NOT vendored in this repo. We track a
# single pinned release (config.env) and layer onto it:
#
#   1. three security patches that live in compiled JS (patches/web/*), which
#      require a webpack rebuild from the pinned source (stage "web-builder");
#   2. runtime security patches in Python + Jinja templates (patches/runtime/*),
#      applied directly onto the official image's /pgadmin4;
#   3. the HeLx startup overlay (root/) and system config (config_system.py).
#
# The official image already provides everything else we used to fork for:
# /entrypoint.sh (pgAdmin's own entrypoint, which root/start-pgadmin.sh calls),
# /venv, /pgadmin4, and PG client tools 13-18 under /usr/local/pgsql-*.
#
# To follow upstream, bump BASE_IMAGE_TAG and UPSTREAM_TAG in config.env in
# lockstep (dpage/pgadmin4:X.Y <-> REL-X_Y). See HELX.md and patches/README.md.
# If the three JS patches are accepted upstream, delete stage "web-builder" and
# its COPY below and this becomes a pure-overlay image with no build step.

ARG BASE_IMAGE=docker.io/dpage/pgadmin4
ARG BASE_IMAGE_TAG=9.19
ARG UPSTREAM_TAG=REL-9_19
ARG NODE_IMAGE=docker.io/library/node:22-bookworm

#############################################################################
# Stage 1 -- rebuild the web bundle with the HeLx JS security patches.
#
# dpage/pgadmin4 ships only compiled bundles, so the _.escape() XSS fixes in
# partition.ui.js / table.ui.js cannot be patched at runtime; they need webpack
# to re-run over the pinned source. That source is fetched here and never
# committed to this repo.
#############################################################################
FROM ${NODE_IMAGE} AS web-builder
ARG UPSTREAM_TAG
RUN apt-get update && apt-get install -y --no-install-recommends \
      git ca-certificates python3 build-essential && \
    rm -rf /var/lib/apt/lists/*

WORKDIR /src
RUN git clone --depth 1 --branch "${UPSTREAM_TAG}" \
      https://github.com/pgadmin-org/pgadmin4.git .

COPY patches/web/ /patches/web/
RUN for p in /patches/web/*.patch; do echo ">> applying $p"; git apply -p1 "$p"; done

WORKDIR /src/web
RUN corepack enable && corepack prepare yarn@3.6.4 --activate && \
    yarn install && \
    yarn run bundle

#############################################################################
# Stage 2 -- the HeLx image: official pgAdmin + patches + overlay.
#############################################################################
FROM ${BASE_IMAGE}:${BASE_IMAGE_TAG} AS final
ARG BASE_IMAGE_TAG
ARG UPSTREAM_TAG

LABEL org.opencontainers.image.title="pgAdmin 4 for HeLx" \
      org.opencontainers.image.source="https://github.com/helxplatform/pgadmin4-ldap" \
      org.helx.upstream.image="dpage/pgadmin4:${BASE_IMAGE_TAG}" \
      org.helx.upstream.tag="${UPSTREAM_TAG}"

# HeLx runtime defaults. The stock dpage /entrypoint.sh reads these PGADMIN_*
# env vars (writing PGADMIN_CONFIG_* into config_distro.py) and, in desktop
# mode, skips the DEFAULT_EMAIL/PASSWORD requirement. These carry forward the
# old fork's desktop-mode configuration; a deployment can override any of them.
ENV PGADMIN_LISTEN_PORT=8080 \
    PGADMIN_DISABLE_POSTFIX="True" \
    PGADMIN_CONFIG_SERVER_MODE="False" \
    PGADMIN_CONFIG_MASTER_PASSWORD_REQUIRED="False" \
    PGADMIN_DEFAULT_EMAIL="user@domain.com" \
    PGADMIN_DEFAULT_PASSWORD="pgadmin-setup-secret" \
    PGADMIN_CONFIG_UPGRADE_CHECK_ENABLED="False" \
    PYTHONPATH=/pgadmin4/

USER root

# Apply the runtime (Python + Jinja template) security patches onto pgAdmin's
# own source in the image. `patch` is not in the Alpine base; add it only for
# this step and remove it again so the image gains no lasting tooling.
COPY patches/runtime/ /patches/runtime/
RUN apk add --no-cache --virtual .helx-patch patch && \
    for p in /patches/runtime/*.patch; do \
      echo ">> applying $p"; \
      patch -p2 -d /pgadmin4 < "$p"; \
    done && \
    apk del .helx-patch && \
    rm -rf /patches

# Overlay the rebuilt web bundle carrying the JS security fixes.
COPY --from=web-builder /src/web/pgadmin/static/js/generated \
     /pgadmin4/pgadmin/static/js/generated

# HeLx startup overlay (start.sh, start-pgadmin.sh, /helx) and system config
# (/etc/pgadmin/config_system.py). HeLx runs this under an arbitrary UID, so
# the overlay must not assume the image's own user owns anything.
COPY root /

# Make the paths the entrypoint writes to usable by an arbitrary UID in group 0,
# as the OpenShift restricted SCC assigns. config_distro.py is created+writable
# the same way the upstream fork did, so the stock /entrypoint.sh can write it.
# /home/$USER must exist at BUILD time: HeLx deployments can mount the root
# filesystem read-only (OpenShift restricted SCC + readOnlyRootFilesystem),
# so start.sh cannot create the home directory at runtime. Create it here and
# make it group-0 writable so the arbitrary UID can use it if the FS is writable.
RUN mkdir -p /run/pgadmin /var/lib/pgadmin /home/helx && \
    chgrp -R 0 /home /pgadmin4 /venv && \
    chmod -R g=u /home /pgadmin4 /venv && \
    chown root:root /run/pgadmin /var/lib/pgadmin && \
    chmod 1777 /run/pgadmin /var/lib/pgadmin && \
    touch /pgadmin4/config_distro.py && \
    chown root:root /pgadmin4/config_distro.py && \
    chmod 1777 /pgadmin4/config_distro.py

# No USER directive: HeLx runs under OpenShift's restricted SCC (arbitrary UID);
# root/start.sh derives identity dynamically (id -u) plus the /helx/*.sh overlay.

VOLUME /var/lib/pgadmin
EXPOSE 80 443

ENTRYPOINT ["/start.sh"]
