# shellcheck shell=bash
# Shared helpers for the ddev-silverstripe-tools commands.
# Sourced by the scripts in commands/web/ via:
#   source "${BASH_SOURCE[0]%/*}/../../lib/silverstripe.sh"
# (resolves to .ddev/lib/silverstripe.sh inside a DDEV project).

# Echoes the installed silverstripe/framework version (e.g. "6.0.1").
# Echoes nothing when composer, jq or the framework package is unavailable.
ss_framework_version() {
  composer show silverstripe/framework --format=json 2>/dev/null \
    | jq -r '.versions[0] // empty' 2>/dev/null || true
}

# Echoes the major version of the installed silverstripe/framework (e.g. "6").
# Echoes nothing when the version cannot be determined.
ss_major_version() {
  local version
  version="$(ss_framework_version)"
  if [[ -n "$version" ]]; then
    echo "${version%%.*}"
  fi
}

# --- live server helpers (used by backup-live and pull-live) ----------------

# Echoes the configured live ssh target (DDEV_SILVERSTRIPE_LIVE_SSH); empty when unset.
live_ssh_target() {
  printf '%s' "${DDEV_SILVERSTRIPE_LIVE_SSH:-}"
}

# Echoes the backup dir on the live server; empty when not derivable.
# Default: ${DDEV_SILVERSTRIPE_LIVE_DEPLOY_PATH}/sspak
live_backup_dir() {
  local dir="${DDEV_SILVERSTRIPE_LIVE_BACKUP_DIR:-}"
  if [[ -z "$dir" && -n "${DDEV_SILVERSTRIPE_LIVE_DEPLOY_PATH:-}" ]]; then
    dir="${DDEV_SILVERSTRIPE_LIVE_DEPLOY_PATH}/sspak"
  fi
  printf '%s' "$dir"
}

# Echoes the webroot on the live server; empty when not derivable.
# Default: ${DDEV_SILVERSTRIPE_LIVE_DEPLOY_PATH}/current (Deployer layout)
live_webroot() {
  local root="${DDEV_SILVERSTRIPE_LIVE_WEBROOT:-}"
  if [[ -z "$root" && -n "${DDEV_SILVERSTRIPE_LIVE_DEPLOY_PATH:-}" ]]; then
    root="${DDEV_SILVERSTRIPE_LIVE_DEPLOY_PATH}/current"
  fi
  printf '%s' "$root"
}

# Echoes the path of the backup tool installed on the live server (ssbak preferred,
# then sspak, then the project-local vendor/bin/sspak in $2); empty when none found.
remote_backup_tool() {
  local target="$1" webroot="${2:-}"
  ssh -o BatchMode=yes -o ConnectTimeout=10 "$target" \
    "command -v ssbak || command -v sspak || { [ -x '$webroot/vendor/bin/sspak' ] && echo '$webroot/vendor/bin/sspak'; }" \
    2>/dev/null | head -n 1 || true
}
