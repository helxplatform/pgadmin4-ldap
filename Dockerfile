########################################################################
#
# pgAdmin 4 - PostgreSQL Tools
#
# Converted from Alpine to Ubuntu
#
#########################################################################

#########################################################################
# Create a Node container which will be used to build the JS components
# and clean up the web/ source code
#########################################################################

FROM debian:bookworm AS app-builder

RUN apt-get update && apt-get install -y \
    autoconf \
    automake \
    bash \
    curl \
    g++ \
    git \
    libjpeg-dev \
    libpng-dev \
    libtool \
    make \
    nasm \
    zlib1g-dev && \
    curl -fsSL https://deb.nodesource.com/setup_22.x | bash - && \
    apt-get install -y nodejs && \
    node -e 'const [a,b,c]=process.versions.node.split(".").map(Number); process.exit(a===22 && (b>23 || (b===23 && c>=4)) ? 0 : 1)' && \
    corepack enable && \
<<<<<<< HEAD
    corepack prepare yarn@3.6.4 --activate && \
    rm -rf /var/lib/apt/lists/*

# Copy and clean the source
COPY web /pgadmin4/web
COPY .git /pgadmin4/.git
RUN rm -rf /pgadmin4/web/*.log /pgadmin4/web/config_*.py /pgadmin4/web/node_modules

WORKDIR /pgadmin4/web
RUN yarn set version stable && \
    yarn install && \
=======
    yarn install --immutable && \
>>>>>>> refs/tags/REL-9_20
    yarn run bundle && \
    rm -rf node_modules yarn.lock package.json


#########################################################################
# Create the base environment for Python
#########################################################################

FROM debian:bookworm AS env-builder

<<<<<<< HEAD
=======
# Install dependencies
#
# libpq is a runtime dependency of psycopg's C extension: psycopg[c] is built
# from source against postgresql-dev, but that is removed with build-deps
# below, so libpq.so.5 must be installed separately to survive. Without it,
# importing psycopg (which the Sphinx docs build does, via config.py) fails
# with "no pq wrapper available".
RUN apk add --no-cache \
        make \
        libpq && \
    apk add --no-cache --virtual build-deps \
        build-base \
        openssl-dev \
        libffi-dev \
        postgresql-dev \
        krb5-dev \
        rust \
        cargo \
        zlib-dev \
        libjpeg-turbo-dev \
        libpng-dev
>>>>>>> refs/tags/REL-9_20
COPY requirements.txt /
RUN apt-get update && apt-get install -y \
    python3 \
    python3-pip \
    python3-venv \
    build-essential \
    libssl-dev \
    libffi-dev \
    libpq-dev \
    libkrb5-dev \
    rustc \
    cargo \
    zlib1g-dev \
    libjpeg-dev \
    libpng-dev \
    python3-dev && \
    python3 -m venv /venv && \
    /venv/bin/pip install --upgrade "pip>=26.2.2" -r requirements.txt && \
    rm -rf /var/lib/apt/lists/*

# Remove the files pgAdmin never uses. The script reads the language list from
# web/config.py, so it is copied in separately to avoid a change to it
# reinstalling the requirements above.
COPY pkg/prune_site_packages.py /prune/pkg/
COPY web/config.py /prune/web/
RUN /venv/bin/python3 /prune/pkg/prune_site_packages.py /venv

#########################################################################
# Build the documentation
#########################################################################

FROM env-builder AS docs-builder

# Install Sphinx
RUN apt-get update && apt-get install -y locales && \
    echo "en_US.UTF-8 UTF-8" > /etc/locale.gen && \
    locale-gen && \
    update-locale LANG=en_US.UTF-8 && \
    /venv/bin/python3 -m pip install sphinx sphinxcontrib-youtube

# Copy the docs from the local tree. Explicitly remove any existing builds that may be present
COPY docs /pgadmin4/docs
COPY web /pgadmin4/web


# Build the docs and clean up
RUN rm -rf /pgadmin4/docs/en_US/_build && \
    LC_ALL=en_US.UTF-8 LANG=en_US.UTF-8 /venv/bin/sphinx-build /pgadmin4/docs/en_US /pgadmin4/docs/en_US/_build/html && \
    rm -rf /pgadmin4/docs/en_US/_build/html/.doctrees \
           /pgadmin4/docs/en_US/_build/html/_sources \
           /pgadmin4/docs/en_US/_build/html/_static/*.png



#########################################################################
# Final Container
#########################################################################

<<<<<<< HEAD
FROM debian:bookworm
=======
FROM postgres:14-alpine AS pg14-builder
FROM postgres:15-alpine AS pg15-builder
FROM postgres:16-alpine AS pg16-builder
FROM postgres:17-alpine AS pg17-builder
FROM postgres:18-alpine AS pg18-builder
FROM postgres:19-alpine AS pg19-builder
>>>>>>> refs/tags/REL-9_20

# Environment variables
ENV PGADMIN_LISTEN_PORT=8080
ENV PGADMIN_DISABLE_POSTFIX="True"
ENV PGADMIN_CONFIG_SERVER_MODE="False"
ENV PGADMIN_CONFIG_MASTER_PASSWORD_REQUIRED="False"
ENV PGADMIN_SETUP_PASSWORD="pgadmin-setup-secret"
ENV PGADMIN_SETUP_EMAIL="user@domain.com"
ENV PGADMIN_CONFIG_UPGRADE_CHECK_ENABLED="False"

<<<<<<< HEAD
ENV PYTHONPATH=/pgadmin4/

ENV OPENSSL_FORCE_FIPS_MODE=0
=======
# Copy the PG binaries
COPY --from=pg14-builder /usr/local/bin/pg_dump /usr/local/pgsql/pgsql-14/
COPY --from=pg14-builder /usr/local/bin/pg_dumpall /usr/local/pgsql/pgsql-14/
COPY --from=pg14-builder /usr/local/bin/pg_restore /usr/local/pgsql/pgsql-14/
COPY --from=pg14-builder /usr/local/bin/psql /usr/local/pgsql/pgsql-14/
>>>>>>> refs/tags/REL-9_20

RUN apt-get update && apt-get install -y --no-install-recommends \
    curl \
    ca-certificates && \
    install -d /usr/share/postgresql-common/pgdg && \
    curl -o /usr/share/postgresql-common/pgdg/apt.postgresql.org.asc --fail https://www.postgresql.org/media/keys/ACCC4CF8.asc && \
    echo "deb [signed-by=/usr/share/postgresql-common/pgdg/apt.postgresql.org.asc] https://apt.postgresql.org/pub/repos/apt bookworm-pgdg main" > /etc/apt/sources.list.d/pgdg.list && \
    apt-get update && \
    apt-get install -y --no-install-recommends \
        postgresql-client-14 postgresql-client-15 postgresql-client-16 \
        postgresql-client-17 postgresql-client-18 && \
    for v in 14 15 16 17 18; do ln -s /usr/lib/postgresql/$v/bin /usr/local/pgsql-$v; done && \
    rm -rf /var/lib/apt/lists/*



<<<<<<< HEAD
# Copy in the startup scripts
COPY pkg/docker/run_pgadmin.py /pgadmin4/
COPY pkg/docker/gunicorn_config.py /pgadmin4/
=======
COPY --from=pg18-builder /usr/local/bin/pg_dump /usr/local/pgsql/pgsql-18/
COPY --from=pg18-builder /usr/local/bin/pg_dumpall /usr/local/pgsql/pgsql-18/
COPY --from=pg18-builder /usr/local/bin/pg_restore /usr/local/pgsql/pgsql-18/
COPY --from=pg18-builder /usr/local/bin/psql /usr/local/pgsql/pgsql-18/

COPY --from=pg19-builder /usr/local/bin/pg_dump /usr/local/pgsql/pgsql-19/
COPY --from=pg19-builder /usr/local/bin/pg_dumpall /usr/local/pgsql/pgsql-19/
COPY --from=pg19-builder /usr/local/bin/pg_restore /usr/local/pgsql/pgsql-19/
COPY --from=pg19-builder /usr/local/bin/psql /usr/local/pgsql/pgsql-19/

#########################################################################
# Assemble everything into the final container.
#########################################################################

FROM python:3-alpine

# Install runtime dependencies
RUN apk update && apk upgrade && \
    apk add \
        bash \
        postfix \
        krb5-libs \
        libcurl \
        libjpeg-turbo \
        shadow \
        sudo \
        tzdata \
        libedit \
        libldap \
        libcap \
        su-exec && \
    rm -rf /var/cache/apk/*

# Copy in the Python packages
COPY --from=env-builder /venv /venv

# Copy in the tools
COPY --from=tool-builder /usr/local/pgsql /usr/local/
COPY --from=pg19-builder /usr/local/lib/libpq.so.5.19 /usr/local/lib/libpq-oauth.so /usr/lib/liblz4.so.1.10.0 /usr/lib/

RUN ln -s libpq.so.5.19 /usr/lib/libpq.so.5 && \
    ln -s libpq.so.5.19 /usr/lib/libpq.so && \
    ln -s liblz4.so.1.10.0 /usr/lib/liblz4.so.1

WORKDIR /pgadmin4
ENV PYTHONPATH=/pgadmin4

# Copy in the code and docs
COPY --from=app-builder /pgadmin4/web /pgadmin4
COPY --from=docs-builder /pgadmin4/docs/en_US/_build/html/ /pgadmin4/docs
COPY pkg/docker/run_pgadmin.py pkg/docker/gunicorn_config.py /pgadmin4/
>>>>>>> refs/tags/REL-9_20
COPY pkg/docker/entrypoint.sh /entrypoint.sh

# Config and startup files
COPY root /

# Code and docs
COPY --from=app-builder /pgadmin4/web /pgadmin4
COPY --from=docs-builder /pgadmin4/docs/en_US/_build/html/ /pgadmin4/docs

# Dependencies
COPY DEPENDENCIES /pgadmin4/DEPENDENCIES

# Install packages including LDAP
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y \
    ca-certificates \
    curl \
    gnupg \
    krb5-user \
    less \
    libcap2-bin \
    libjpeg-dev \
    libnss-ldapd \
    lsb-release \
    openssl \
    python3 \
    python3-pip \
    python3-venv \
    tzdata \
    vim \
    less \
    postgresql-common

# eMudhra CA compromise (DSA-6572-1): require the bookworm-security
# ca-certificates that distrusts "emSign ECC Root CA - G3", so a stale cached
# layer can never ship the compromised root.
RUN apt-get update && \
    apt-get install -y --only-upgrade ca-certificates && \
    dpkg --compare-versions "$(dpkg-query -W -f='${Version}' ca-certificates)" ge 20250419~deb12u2 && \
    update-ca-certificates --fresh && \
    ! ls /etc/ssl/certs /usr/share/ca-certificates/mozilla | grep -q "emSign_ECC_Root_CA_-_G3" && \
    # Debian's python3-pip already resolves certifi.where() to the system
    # bundle; point its stale vendored cacert.pem there too.
    ln -sf /etc/ssl/certs/ca-certificates.crt /usr/lib/python3/dist-packages/pip/_vendor/certifi/cacert.pem

COPY --from=env-builder /venv /venv

RUN /venv/bin/pip install psycopg[binary,pool] gunicorn==23.0.0 && \
    rm -rf /var/lib/apt/lists/* && \
    ! find / -xdev -name cacert.pem -exec grep -l "emSign ECC Root CA - G3" {} + | grep .

RUN mkdir -p /run/pgadmin /var/lib/pgadmin && \
    chgrp -R 0 /home /pgadmin4 /venv && \
    chmod -R g=u /home /pgadmin4 /venv && \
    chown root:root /run/pgadmin /var/lib/pgadmin && \
    chmod 1777 /run/pgadmin /var/lib/pgadmin && \
    touch /pgadmin4/config_distro.py && \
    chown root:root /pgadmin4/config_distro.py && \
    chmod 1777 /pgadmin4/config_distro.py && \
    chmod 0644 /etc/passwd   && \
    chmod 0600 /etc/passwd-  && \
    chmod 0644 /etc/group    && \
    chmod 0600 /etc/group-   && \
    chmod 0640 /etc/gshadow  && \
    chmod 0640 /etc/gshadow- && \
    chmod 0640 /etc/shadow   && \
    chmod 0600 /etc/shadow-

# No USER directive: HeLx runs this under OpenShift's restricted SCC (arbitrary
# UID), and start.sh derives identity dynamically (id -u) plus the injected
# /helx/*.sh overlay. A hardcoded `USER pgadmin` referenced a user that is never
# created -- ignored in-cluster and breaks plain `docker run`.

VOLUME /var/lib/pgadmin
EXPOSE 80 443

ENTRYPOINT ["/start.sh"]
