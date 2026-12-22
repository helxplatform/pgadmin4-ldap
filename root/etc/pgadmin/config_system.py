# The server mode determines whether or not we're running on a web server
# requiring user authentication, or desktop mode which uses an automatic
# default login.
#
# DO NOT DISABLE SERVER MODE IF RUNNING ON A WEBSERVER!!
#
# We only set SERVER_MODE if it's not already set. That's to allow the
# runtime to force it to False.
#
# NOTE: If you change the value of SERVER_MODE or DATA_DIR in an included
#       config file, you may also need to redefine any values below that are
#       derived from it, notably various paths such as LOG_FILE, SQLITE_PATH,
#       SESSION_DB_PATH, STORAGE_DIR, KERBEROS_CCACHE_DIR, and
#       AZURE_CREDENTIAL_CACHE_DIR
SERVER_MODE = False

# SESSION_EXPIRATION_TIME is the interval in Days. Session will be
# expire after the specified number of *days*.
SESSION_EXPIRATION_TIME = 1

# Maximum allowed idle time in minutes before which releasing the connection
# for the particular session. (in minutes)
MAX_SESSION_IDLE_TIME = 60

# USER_INACTIVITY_TIMEOUT is interval in Seconds. If the pgAdmin screen is left
# unattended for <USER_INACTIVITY_TIMEOUT> seconds then the user will
# be logged out. When set to 0, the timeout will be disabled.
# If pgAdmin doesn't detect any activity in the time specified (in seconds),
# the user will be forcibly logged out from pgAdmin. Set to zero to disable
# the timeout.
# Note: This is applicable only for SERVER_MODE=True.
# USER_INACTIVITY_TIMEOUT = 3600  # 1 hour

# CHECK_SESSION_FILES_INTERVAL is interval in Hours. Application will check
# the session files for cleanup after specified number of *hours*.
CHECK_SESSION_FILES_INTERVAL = 24

# Set it to True, to enable the two-factor authentication
MFA_ENABLED = False

##########################################################################
# Master password is used to encrypt/decrypt saved server passwords
# Applicable for desktop mode only
##########################################################################
MASTER_PASSWORD_REQUIRED = False

# User ID (email address) to use for the default user in desktop mode.
DESKTOP_USER="user@domain.com"

# Password exec commands run arbitrary shell commands when connecting, and a
# server definition carrying one can be imported from a shared directory.
# NOTE: deprecated upstream as of pgAdmin 9.19 (no longer has effect); kept
# here harmlessly for older bases. Desktop-mode passexec is now the upstream
# default, which is why the fork's old passexec patches were dropped.
ENABLE_SERVER_PASS_EXEC_CMD = False

##########################################################################
# HeLx security hardening
#
# These are plain settings, so they live here in the system-config overlay
# rather than as a patch to the frequently-changed web/config.py. evaluate_
# config.py folds config_system.py into the config module namespace, so a new
# key defined here (e.g. SOCKETIO_CORS_ALLOWED_ORIGINS) is visible as
# config.<NAME> at runtime -- which is what the socket.io patch relies on.
##########################################################################

# Origins allowed to open Socket.IO connections (PSQL tool, ERD, Schema Diff).
# None accepts only the origin pgAdmin is served from (derived from Host and
# X-Forwarded-Proto/X-Forwarded-Host). Upstream hard-codes "*", which lets any
# site open these connections, including the PSQL terminal; patch 10 makes
# socketio.init_app honour this setting instead. Set to a list such as
# ['https://pgadmin.example.com'] if a proxy rewrites those headers.
SOCKETIO_CORS_ALLOWED_ORIGINS = None

# HeLx serves pgAdmin inside a reverse-proxied iframe path; the stricter
# upstream default breaks window interactions there.
CROSS_ORIGIN_OPENER_POLICY = "unsafe-none"
