#!/bin/bash

set -eoux pipefail

declare -i CURRENT_UID=`id -u`
export USER=${USER-"helx"}
export USER_UID=${CURRENT_UID-"1000"}
export USER_GID=${USER_GID-"0"}
export DEFAULT_USER="pgadmin"
# Use NB_PREFIX for base path of ttyd if it is set and BASE_PATH is not set.
# NB_PREFIX will be set if launched from HeLx.
export NB_PREFIX=${NB_PREFIX-"/"}
# if SCRIPT_NAME is set then use that and override NB_PREFIX if set.
# SCRIPT_NAME is used to define the URL prefix if not "/".
export SCRIPT_NAME=${SCRIPT_NAME-$NB_PREFIX}

if [ $CURRENT_UID -ne 0 ]
then
  export HOME="/home/$USER"
else
  export HOME="/root"
fi

# Change to the root directory to mitigate problems if the current working
# directory is deleted.
cd /

# Add other init scripts in $HELX_SCRIPTS_DIR with ".sh" as their extension.
# To run in a certain order, name them appropriately.
HELX_SCRIPT_DIR=/helx
INIT_SCRIPTS_TO_RUN=$(ls -1 $HELX_SCRIPT_DIR/*.sh) || true
for INIT_SCRIPT in $INIT_SCRIPTS_TO_RUN
do
  echo "Running $INIT_SCRIPT"
  $INIT_SCRIPT
done

# Change CWD to /home/$USER so it is the starting point for shells. The home
# directory is created at build time (see Dockerfile) precisely so this works
# under a read-only root filesystem; the mkdir is a best-effort no-op kept only
# for the case of a non-default $USER on a writable FS, and must never abort
# startup when the root FS is read-only.
mkdir -p "$HOME" 2>/dev/null || true
# Both the mkdir above and this cd must be non-fatal: under a read-only root FS
# with a non-default $USER, /home/$USER neither exists (only the default user's
# home is created at build time) nor can be created, and a bare `cd` would abort
# startup under `set -e`. Fall back to a writable dir so pgAdmin still starts
# (its data dir is set explicitly via PGADMIN_CONFIG_DATA_DIR, not $HOME).
if ! cd "$HOME" 2>/dev/null; then
  export HOME=/tmp
  cd "$HOME" 2>/dev/null || cd /
fi

# Where user-specific non-essential (cached) data should be written (analogous to /var/cache).
# Should default to $HOME/.cache.
# https://wiki.archlinux.org/title/XDG_Base_Directory
export XDG_CACHE_HOME=$HOME/.cache

FINAL_COMMAND=${FINAL_COMMAND-"/start-pgadmin.sh"}
$FINAL_COMMAND
