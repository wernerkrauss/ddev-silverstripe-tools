#!/usr/bin/env bats

bats_require_minimum_version 1.5.0

# Unit tests for the remaining commands/web/* scripts: missing-binary handling
# (exit 127 + install hint), argument passthrough, and fallback logic.
# No DDEV required: php/composer/jq/yarn and the project-local binaries are stubbed.
#
# Run locally from the add-on root directory (only bats-core required):
#   bats ./tests/web-commands.bats
# The tests also run in CI via `bats tests` (ddev/github-action-add-on-test),
# so they must not carry the `release` tag.

setup() {
  export DIR="$(cd "$(dirname "${BATS_TEST_FILENAME}")/.." >/dev/null 2>&1 && pwd)"
  export CMD="$DIR/commands/web"
  export TESTDIR="$(mktemp -d "${TMPDIR:-/tmp}/web-commands.XXXXXX")"

  mkdir -p "$TESTDIR/bin" "$TESTDIR/project/vendor/bin"

  # Stub "php": drops "-d ..." arguments and executes the rest
  cat > "$TESTDIR/bin/php" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "-d" ]]; then shift 2; fi
exec "$@"
EOF

  # Stub composer: logs args to stderr and answers "show silverstripe/framework" from $SS_FRAMEWORK_JSON
  cat > "$TESTDIR/bin/composer" <<'EOF'
#!/usr/bin/env bash
echo "COMPOSER_ARGS: $*" >&2
if [[ "$*" == *"show silverstripe/framework"* ]]; then printf '%s' "${SS_FRAMEWORK_JSON:-}"; fi
EOF

  # Stub jq: drains stdin (avoids SIGPIPE in the composer | jq pipeline), prints $JQ_RESULT
  cat > "$TESTDIR/bin/jq" <<'EOF'
#!/usr/bin/env bash
cat > /dev/null
printf '%s\n' "${JQ_RESULT:-}"
EOF

  chmod +x "$TESTDIR/bin/php" "$TESTDIR/bin/composer" "$TESTDIR/bin/jq"
  export PATH="$TESTDIR/bin:$PATH"

  # Clean PATH dir with only core tools symlinked. Tests that assert a tool is
  # NOT installed run with this PATH, because CI runners and dev machines may
  # have e.g. yamllint or sake installed globally.
  mkdir -p "$TESTDIR/cleanbin"
  local t
  for t in bash find sort head cat basename mkdir uname dirname; do
    ln -s "$(command -v "$t")" "$TESTDIR/cleanbin/$t"
  done
}

teardown() {
  rm -rf "$TESTDIR"
}

# Creates an executable stub binary inside the stub project: make_bin <relpath> <label>
make_bin() {
  local path="$TESTDIR/project/$1" label="$2"
  mkdir -p "$(dirname "$path")"
  {
    echo '#!/usr/bin/env bash'
    echo "echo \"$label ARGS: \$*\""
  } > "$path"
  chmod +x "$path"
}

# Creates an executable stub tool on PATH: make_tool <name> <label>
make_tool() {
  {
    echo '#!/usr/bin/env bash'
    echo "echo \"$2 ARGS: \$*\""
  } > "$TESTDIR/bin/$1"
  chmod +x "$TESTDIR/bin/$1"
}

# Copies a command script and rewrites the hardcoded /mnt/ddev_config/commands/web
# path to a stub tree: stage_cmd <name>
# Staged at $TESTDIR/ddev-commands/web/<name> so that the relative lib source
# path (../../lib/silverstripe.sh) resolves to $TESTDIR/lib/silverstripe.sh.
stage_cmd() {
  mkdir -p "$TESTDIR/ddev-commands/web" "$TESTDIR/lib"
  cp "$DIR/lib/silverstripe.sh" "$TESTDIR/lib/silverstripe.sh"
  sed "s|/mnt/ddev_config/commands/web|$TESTDIR/ddev-commands/web|g" "$CMD/$1" > "$TESTDIR/ddev-commands/web/$1"
}

# Creates a stub for a sibling command at the rewritten ddev path: stage_sibling <name> <label>
stage_sibling() {
  mkdir -p "$TESTDIR/ddev-commands/web"
  {
    echo '#!/usr/bin/env bash'
    echo "echo \"$2 ARGS: \$*\""
  } > "$TESTDIR/ddev-commands/web/$1"
  chmod +x "$TESTDIR/ddev-commands/web/$1"
}

# run_cmd <script-or-path> [args...] — runs from the stub project dir
run_cmd() {
  local script="$1"; shift
  [[ "$script" == */* ]] || script="$CMD/$script"
  cd "$TESTDIR/project" || return 1
  run bash "$script" "$@"
}

# run_cmd_127 <script-or-path> [args...] — like run_cmd, but for expected exit 127
run_cmd_127() {
  local script="$1"; shift
  [[ "$script" == */* ]] || script="$CMD/$script"
  cd "$TESTDIR/project" || return 1
  run -127 bash "$script" "$@"
}

assert_status() {
  if [ "$status" -ne "$1" ]; then
    echo "expected exit status $1, got $status" >&3
    echo "output: $output" >&3
    return 1
  fi
}

assert_output_contains() {
  case "$output" in
    *"$1"*) ;;
    *)
      echo "output does not contain: $1" >&3
      echo "output was: $output" >&3
      return 1
      ;;
  esac
}

assert_output_not_contains() {
  case "$output" in
    *"$1"*)
      echo "output should not contain: $1" >&3
      echo "output was: $output" >&3
      return 1
      ;;
    *)
      ;;
  esac
}

# --- stan -------------------------------------------------------------------

@test "stan: missing vendor/bin/phpstan exits 127 with install hint" {
  run_cmd_127 stan
  assert_output_contains "Error: phpstan is not installed."
  assert_output_contains "composer require --dev phpstan/phpstan"
}

@test "stan: passes arguments to vendor/bin/phpstan" {
  make_bin vendor/bin/phpstan PHPSTAN
  run_cmd stan analyze --level=5
  assert_status 0
  assert_output_contains "PHPSTAN ARGS: analyze --level=5"
}

# --- rector -----------------------------------------------------------------

@test "rector: missing vendor/bin/rector exits 127 with install hint" {
  run_cmd_127 rector
  assert_output_contains "Error: rector is not installed."
  assert_output_contains "composer require --dev rector/rector"
}

@test "rector: passes arguments to vendor/bin/rector" {
  make_bin vendor/bin/rector RECTOR
  run_cmd rector process src --dry-run
  assert_status 0
  assert_output_contains "RECTOR ARGS: process src --dry-run"
}

# --- tinker -----------------------------------------------------------------

@test "tinker: missing vendor/bin/ssshell exits 127 with install hint" {
  run_cmd_127 tinker
  assert_output_contains "Error: pstaender/ssshell is not installed."
  assert_output_contains "composer require --dev pstaender/ssshell"
}

@test "tinker: runs vendor/bin/ssshell" {
  make_bin vendor/bin/ssshell SSSHELL
  run_cmd tinker
  assert_status 0
  assert_output_contains "SSSHELL ARGS:"
}

# --- lint -------------------------------------------------------------------

@test "lint: missing vendor/bin/phpcs exits 127 with install hint" {
  run_cmd_127 lint
  assert_output_contains "Error: phpcs is not installed."
  assert_output_contains "composer require --dev squizlabs/php_codesniffer"
}

@test "lint: passes arguments to phpcs and skips prettier without theme path" {
  make_bin vendor/bin/phpcs PHPCS
  run_cmd lint --standard=PSR12
  assert_status 0
  assert_output_contains "PHPCS ARGS: --standard=PSR12"
  assert_output_not_contains "PRETTIER ARGS"
}

@test "lint: runs prettier check when DDEV_SILVERSTRIPE_THEME_PATH is set" {
  make_bin vendor/bin/phpcs PHPCS
  stage_cmd lint
  stage_sibling prettier PRETTIER
  mkdir -p "$TESTDIR/project/themes/mytheme"
  export DDEV_SILVERSTRIPE_THEME_PATH="themes/mytheme"
  run_cmd "$TESTDIR/ddev-commands/web/lint" --standard=PSR12
  assert_status 0
  assert_output_contains "PHPCS ARGS: --standard=PSR12"
  assert_output_contains "PRETTIER ARGS: check"
}

# --- fix --------------------------------------------------------------------

@test "fix: missing vendor/bin/phpcbf exits 127 with install hint" {
  run_cmd_127 fix
  assert_output_contains "Error: phpcbf is not installed."
}

@test "fix: runs phpcbf and prettier write" {
  make_bin vendor/bin/phpcbf PHPCBF
  stage_cmd fix
  stage_sibling prettier PRETTIER
  run_cmd "$TESTDIR/ddev-commands/web/fix"
  assert_status 0
  assert_output_contains "PHPCBF ARGS:"
  assert_output_contains "PRETTIER ARGS: write"
}

# --- jack -------------------------------------------------------------------

@test "jack: missing jack and swiss-knife exits 127, deprecation warning on stderr" {
  run_cmd_127 jack
  assert_output_contains "DEPRECATED"
  assert_output_contains "Error: rector/swiss-knife (or rector/jack) is not installed."
}

@test "jack: prefers vendor/bin/jack" {
  make_bin vendor/bin/jack JACK
  make_bin vendor/bin/swiss-knife SWISSKNIFE
  run_cmd jack check
  assert_status 0
  assert_output_contains "DEPRECATED"
  assert_output_contains "JACK ARGS: check"
  assert_output_not_contains "SWISSKNIFE ARGS"
}

@test "jack: falls back to vendor/bin/swiss-knife" {
  make_bin vendor/bin/swiss-knife SWISSKNIFE
  run_cmd jack check
  assert_status 0
  assert_output_contains "SWISSKNIFE ARGS: check"
}

# --- check-outdated-dependencies ---------------------------------------------

@test "check-outdated-dependencies: missing swiss-knife and jack exits 127" {
  run_cmd_127 check-outdated-dependencies
  assert_output_contains "Error: rector/swiss-knife is not installed."
  assert_output_contains "composer require --dev rector/swiss-knife"
}

@test "check-outdated-dependencies: prefers swiss-knife with breakpoint action" {
  make_bin vendor/bin/swiss-knife SWISSKNIFE
  make_bin vendor/bin/jack JACK
  run_cmd check-outdated-dependencies --foo
  assert_status 0
  assert_output_contains "SWISSKNIFE ARGS: breakpoint --foo"
  assert_output_not_contains "JACK ARGS"
}

@test "check-outdated-dependencies: falls back to jack" {
  make_bin vendor/bin/jack JACK
  run_cmd check-outdated-dependencies
  assert_status 0
  assert_output_contains "JACK ARGS: breakpoint"
}

# --- check-cache-dir ---------------------------------------------------------

@test "check-cache-dir: silverstripe-cache/ exists -> exit 0" {
  mkdir -p "$TESTDIR/project/silverstripe-cache"
  run_cmd check-cache-dir
  assert_status 0
  assert_output_contains "silverstripe-cache/ exists in the project root."
}

@test "check-cache-dir: directory missing -> exit 124 with /tmp fallback notice" {
  run_cmd check-cache-dir
  assert_status 124
  assert_output_contains "silverstripe-cache/ is missing in the project root."
  assert_output_contains "/tmp"
}

@test "check-cache-dir: disabled via DDEV_SILVERSTRIPE_CHECK_CACHE_DIR=false -> exit 125" {
  export DDEV_SILVERSTRIPE_CHECK_CACHE_DIR=false
  run_cmd check-cache-dir
  assert_status 125
  assert_output_contains "disabled via DDEV_SILVERSTRIPE_CHECK_CACHE_DIR=false"
}

# --- ss-version -------------------------------------------------------------

@test "ss-version: prints the major version of silverstripe/framework (SS6)" {
  export JQ_RESULT="6.1.0"
  run_cmd ss-version
  assert_status 0
  assert_output_contains "6"
}

@test "ss-version: prints the major version of silverstripe/framework (SS5)" {
  export JQ_RESULT="5.3.0"
  run_cmd ss-version
  assert_status 0
  assert_output_contains "5"
}

@test "ss-version: undetectable version exits 127 with install hint" {
  export JQ_RESULT=""
  run_cmd_127 ss-version
  assert_output_contains "could not detect the silverstripe/framework version"
  assert_output_contains "composer require silverstripe/framework"
}

# --- build ------------------------------------------------------------------

@test "build: Silverstripe 6 runs sake db:build --flush" {
  make_bin vendor/bin/sake SAKE
  export SS_FRAMEWORK_JSON='{"versions":["6.0.0"]}'
  export JQ_RESULT="6.0.0"
  run_cmd build
  assert_status 0
  assert_output_contains "SAKE ARGS: db:build --flush"
}

@test "build: older Silverstripe uses project-local sake dev/build flush" {
  make_bin vendor/bin/sake SAKE
  export JQ_RESULT="4.13.0"
  run_cmd build
  assert_status 0
  assert_output_contains "SAKE ARGS: dev/build flush"
}

@test "build: falls back to globally installed sake" {
  make_tool sake SAKE
  export JQ_RESULT="4.13.0"
  run_cmd build
  assert_status 0
  assert_output_contains "SAKE ARGS: dev/build flush"
}

@test "build: no sake anywhere exits 127 with install hint" {
  export JQ_RESULT="4.13.0"
  cd "$TESTDIR/project"
  # sanitized PATH: a globally installed sake on the host must not leak in
  run -127 env PATH="$TESTDIR/bin:$TESTDIR/cleanbin" bash "$CMD/build"
  assert_output_contains "Error: sake not found"
  assert_output_contains "composer require silverstripe/framework"
}

# --- flush ------------------------------------------------------------------

@test "flush: project-local sake runs dev/build flush=1" {
  make_bin vendor/bin/sake SAKE
  run_cmd flush
  assert_status 0
  assert_output_contains "SAKE ARGS: dev/build flush=1"
}

@test "flush: falls back to globally installed sake" {
  make_tool sake SAKE
  run_cmd flush
  assert_status 0
  assert_output_contains "SAKE ARGS: dev/build flush=1"
}

@test "flush: no sake anywhere exits 127 with install hint" {
  cd "$TESTDIR/project"
  run -127 env PATH="$TESTDIR/bin:$TESTDIR/cleanbin" bash "$CMD/flush"
  assert_output_contains "Error: sake not found"
  assert_output_contains "composer require silverstripe/framework"
}

# --- ssbak ------------------------------------------------------------------

@test "ssbak: runs the ssbak binary with arguments" {
  make_tool ssbak SSBAK
  cd "$TESTDIR/project"
  run env SSBAK_BIN="$TESTDIR/bin/ssbak" bash "$CMD/ssbak" load backup.sspak .
  assert_status 0
  assert_output_contains "SSBAK ARGS: load backup.sspak ."
}

@test "ssbak: missing binary is installed from GitHub releases, then run" {
  # stub curl (drains the tarball) and tar (creates the binary in the -C dir)
  cat > "$TESTDIR/bin/curl" <<'EOF'
#!/usr/bin/env bash
cat > /dev/null
EOF
  cat > "$TESTDIR/bin/tar" <<'EOF'
#!/usr/bin/env bash
cat > /dev/null
dir=""
while [[ $# -gt 0 ]]; do
  if [[ "$1" == "-C" ]]; then dir="$2"; shift 2; continue; fi
  shift
done
mkdir -p "$dir"
printf '#!/usr/bin/env bash\necho "SSBAK ARGS: $*"\n' > "$dir/ssbak"
chmod +x "$dir/ssbak"
EOF
  chmod +x "$TESTDIR/bin/curl" "$TESTDIR/bin/tar"
  cd "$TESTDIR/project"
  run env SSBAK_BIN="$TESTDIR/home/bin/ssbak" bash "$CMD/ssbak" save . backup.sspak
  assert_status 0
  assert_output_contains "Installing ssbak from GitHub releases"
  assert_output_contains "SSBAK ARGS: save . backup.sspak"
}

# --- pull-live --------------------------------------------------------------

# ssh/scp stubs: REMOTE_TOOL_RESULT answers the tool check, LATEST_RESULT the ls -t
make_ssh_stubs() {
  cat > "$TESTDIR/bin/ssh" <<EOF
#!/usr/bin/env bash
echo "SSH_CALL: \$*" >> "$TESTDIR/ssh.log"
if [[ "\$*" == *"command -v ssbak"* ]]; then printf '%s\n' "\${REMOTE_TOOL_RESULT:-}"; fi
if [[ "\$*" == *"ls -t"* ]]; then printf '%s\n' "\${LATEST_RESULT:-}"; fi
EOF
  cat > "$TESTDIR/bin/scp" <<EOF
#!/usr/bin/env bash
echo "SCP_CALL: \$*" >> "$TESTDIR/scp.log"
dest="\${@: -1}"
mkdir -p "\$(dirname "\$dest")"
echo fake-sspak > "\$dest"
EOF
  chmod +x "$TESTDIR/bin/ssh" "$TESTDIR/bin/scp"
}

@test "pull-live: missing DDEV_SILVERSTRIPE_LIVE_SSH exits 127 with hint" {
  run_cmd_127 pull-live
  assert_output_contains "DDEV_SILVERSTRIPE_LIVE_SSH is not set"
}

@test "pull-live: missing backup dir and deploy path exits 127" {
  export DDEV_SILVERSTRIPE_LIVE_SSH=deploy@live.example.com
  run_cmd_127 pull-live
  assert_output_contains "DDEV_SILVERSTRIPE_LIVE_BACKUP_DIR or DDEV_SILVERSTRIPE_LIVE_DEPLOY_PATH"
}

@test "pull-live: no backup tool on the live server exits 127 with hint" {
  make_ssh_stubs
  export DDEV_SILVERSTRIPE_LIVE_SSH=deploy@live.example.com
  export DDEV_SILVERSTRIPE_LIVE_BACKUP_DIR=/var/backups/sspak
  export REMOTE_TOOL_RESULT=""
  run_cmd_127 pull-live
  assert_output_contains "neither ssbak nor sspak is installed"
  assert_output_contains "github.com/axllent/ssbak"
}

@test "pull-live: no .sspak file on the live server exits 1" {
  make_ssh_stubs
  export DDEV_SILVERSTRIPE_LIVE_SSH=deploy@live.example.com
  export DDEV_SILVERSTRIPE_LIVE_BACKUP_DIR=/var/backups/sspak
  export REMOTE_TOOL_RESULT=/usr/local/bin/ssbak
  export LATEST_RESULT=""
  run_cmd pull-live
  assert_status 1
  assert_output_contains "no .sspak file found in /var/backups/sspak"
}

@test "pull-live: happy path copies the latest sspak and imports it with ssbak" {
  make_ssh_stubs
  stage_cmd pull-live
  stage_sibling ssbak SSBAK
  make_tool ssbak SSBAK_IN_PATH
  export DDEV_SILVERSTRIPE_LIVE_SSH=deploy@live.example.com
  export DDEV_SILVERSTRIPE_LIVE_BACKUP_DIR=/var/backups/sspak
  export REMOTE_TOOL_RESULT=/usr/local/bin/ssbak
  export LATEST_RESULT=/var/backups/sspak/live-2026-12-10.sspak
  cd "$TESTDIR/project"
  run bash "$TESTDIR/ddev-commands/web/pull-live"
  assert_status 0
  assert_output_contains "Latest backup: /var/backups/sspak/live-2026-12-10.sspak"
  assert_output_contains "SSBAK ARGS: load .ddev/sspak/live-2026-12-10.sspak ."
  assert_output_contains "Imported /var/backups/sspak/live-2026-12-10.sspak"
  grep -q "SCP_CALL:.*deploy@live.example.com:/var/backups/sspak/live-2026-12-10.sspak .ddev/sspak/live-2026-12-10.sspak" "$TESTDIR/scp.log"
}

@test "pull-live: falls back to ddev sspak when ssbak is not available locally" {
  make_ssh_stubs
  stage_cmd pull-live
  stage_sibling sspak SSPAK
  export DDEV_SILVERSTRIPE_LIVE_SSH=deploy@live.example.com
  export DDEV_SILVERSTRIPE_LIVE_DEPLOY_PATH=/var/www/example.com
  export REMOTE_TOOL_RESULT=/usr/bin/sspak
  export LATEST_RESULT=/var/www/example.com/sspak/site.sspak
  cd "$TESTDIR/project"
  run env PATH="$TESTDIR/bin:$TESTDIR/cleanbin" bash "$TESTDIR/ddev-commands/web/pull-live"
  assert_status 0
  assert_output_contains "SSPAK ARGS: load .ddev/sspak/site.sspak"
}

# --- backup-live --------------------------------------------------------------

@test "backup-live: missing DDEV_SILVERSTRIPE_LIVE_SSH exits 127 with hint" {
  run_cmd_127 backup-live
  assert_output_contains "DDEV_SILVERSTRIPE_LIVE_SSH is not set"
}

@test "backup-live: missing backup dir and deploy path exits 127" {
  export DDEV_SILVERSTRIPE_LIVE_SSH=deploy@live.example.com
  run_cmd_127 backup-live
  assert_output_contains "DDEV_SILVERSTRIPE_LIVE_BACKUP_DIR or DDEV_SILVERSTRIPE_LIVE_DEPLOY_PATH"
}

@test "backup-live: missing webroot and deploy path exits 127" {
  export DDEV_SILVERSTRIPE_LIVE_SSH=deploy@live.example.com
  export DDEV_SILVERSTRIPE_LIVE_BACKUP_DIR=/var/backups/sspak
  run_cmd_127 backup-live
  assert_output_contains "DDEV_SILVERSTRIPE_LIVE_WEBROOT or DDEV_SILVERSTRIPE_LIVE_DEPLOY_PATH"
}

@test "backup-live: no backup tool on the live server exits 127 with hint" {
  make_ssh_stubs
  export DDEV_SILVERSTRIPE_LIVE_SSH=deploy@live.example.com
  export DDEV_SILVERSTRIPE_LIVE_DEPLOY_PATH=/var/www/example.com
  export REMOTE_TOOL_RESULT=""
  run_cmd_127 backup-live
  assert_output_contains "neither ssbak nor sspak is installed"
}

@test "backup-live: happy path saves via ssbak in the deploy current webroot" {
  make_ssh_stubs
  export DDEV_SILVERSTRIPE_LIVE_SSH=deploy@live.example.com
  export DDEV_SILVERSTRIPE_LIVE_DEPLOY_PATH=/var/www/example.com
  export REMOTE_TOOL_RESULT=/usr/local/bin/ssbak
  run_cmd backup-live
  assert_status 0
  assert_output_contains "using /usr/local/bin/ssbak in /var/www/example.com/current"
  assert_output_contains "Backup created: /var/www/example.com/sspak/live-"
  grep -q "cd '/var/www/example.com/current' && ssbak save . '/var/www/example.com/sspak/live-" "$TESTDIR/ssh.log"
}

@test "backup-live: sspak fallback warns about size limits and uses sspak save" {
  make_ssh_stubs
  export DDEV_SILVERSTRIPE_LIVE_SSH=deploy@live.example.com
  export DDEV_SILVERSTRIPE_LIVE_DEPLOY_PATH=/var/www/example.com
  export REMOTE_TOOL_RESULT=/usr/bin/sspak
  run_cmd backup-live
  assert_status 0
  assert_output_contains "file size limits"
  grep -q "cd '/var/www/example.com/current' && sspak save '/var/www/example.com/sspak/live-" "$TESTDIR/ssh.log"
}

@test "pull-live --fresh: runs backup-live on the server first, then pulls" {
  make_ssh_stubs
  stage_cmd pull-live
  stage_sibling backup-live BACKUP_LIVE
  make_tool ssbak SSBAK_IN_PATH
  stage_sibling ssbak SSBAK
  export DDEV_SILVERSTRIPE_LIVE_SSH=deploy@live.example.com
  export DDEV_SILVERSTRIPE_LIVE_BACKUP_DIR=/var/backups/sspak
  export REMOTE_TOOL_RESULT=/usr/local/bin/ssbak
  export LATEST_RESULT=/var/backups/sspak/live-fresh.sspak
  cd "$TESTDIR/project"
  run bash "$TESTDIR/ddev-commands/web/pull-live" --fresh
  assert_status 0
  assert_output_contains "BACKUP_LIVE ARGS:"
  assert_output_contains "Latest backup: /var/backups/sspak/live-fresh.sspak"
  assert_output_contains "SSBAK ARGS: load .ddev/sspak/live-fresh.sspak ."
}

# --- sspak ------------------------------------------------------------------

@test "sspak: runs the global sspak binary with arguments" {
  mkdir -p "$TESTDIR/home/.composer/vendor/bin"
  {
    echo '#!/usr/bin/env bash'
    echo 'echo "SSPAK ARGS: $*"'
  } > "$TESTDIR/home/.composer/vendor/bin/sspak"
  chmod +x "$TESTDIR/home/.composer/vendor/bin/sspak"
  cd "$TESTDIR/project"
  run env HOME="$TESTDIR/home" bash "$CMD/sspak" snap list
  assert_status 0
  assert_output_contains "SSPAK ARGS: snap list"
}

@test "sspak: installs sspak globally via composer when missing" {
  mkdir -p "$TESTDIR/home"
  cd "$TESTDIR/project"
  run -127 env HOME="$TESTDIR/home" bash "$CMD/sspak"
  assert_output_contains "COMPOSER_ARGS: global require silverstripe/sspak:dev-master"
}

# --- prettier ---------------------------------------------------------------

@test "prettier: without DDEV_SILVERSTRIPE_THEME_PATH exits 1 with hint" {
  cd "$TESTDIR/project"
  run -1 bash "$CMD/prettier"
  assert_output_contains "Set DDEV_SILVERSTRIPE_THEME_PATH"
}

@test "prettier: theme directory must exist" {
  export DDEV_SILVERSTRIPE_THEME_PATH="themes/missing"
  cd "$TESTDIR/project"
  run -1 bash "$CMD/prettier"
  assert_output_contains "Theme directory not found: themes/missing"
}

@test "prettier: default is check, write with argument" {
  make_tool yarn YARN
  mkdir -p "$TESTDIR/project/themes/mytheme"
  export DDEV_SILVERSTRIPE_THEME_PATH="themes/mytheme"
  cd "$TESTDIR/project"
  run bash "$CMD/prettier"
  assert_status 0
  assert_output_contains "YARN ARGS: --cwd themes/mytheme prettier --check"
  run bash "$CMD/prettier" write
  assert_status 0
  assert_output_contains "YARN ARGS: --cwd themes/mytheme prettier --write"
}

# --- yaml-lint --------------------------------------------------------------

@test "yaml-lint: missing yamllint exits 127 with install hint" {
  cd "$TESTDIR/project"
  # sanitized PATH: GitHub runners have yamllint preinstalled, it must not leak in
  run -127 env PATH="$TESTDIR/cleanbin" bash "$CMD/yaml-lint"
  assert_output_contains "Error: yamllint is not installed in the web container."
}

@test "yaml-lint: no YAML files found exits 0 with message" {
  make_tool yamllint YAMLLINT
  run_cmd yaml-lint
  assert_status 0
  assert_output_contains "No Silverstripe _config or lang YAML files found."
  assert_output_not_contains "YAMLLINT ARGS"
}

@test "yaml-lint: lints _config and lang files, ignoring node_modules" {
  make_tool yamllint YAMLLINT
  mkdir -p "$TESTDIR/project/app/_config" "$TESTDIR/project/app/lang" "$TESTDIR/project/node_modules/mod/_config"
  touch "$TESTDIR/project/app/_config/routes.yml" "$TESTDIR/project/app/lang/en.yml" "$TESTDIR/project/node_modules/mod/_config/x.yml"
  run_cmd yaml-lint
  assert_status 0
  assert_output_contains "YAMLLINT ARGS: --config-file .ddev/.yamllint-silverstripe.yaml"
  assert_output_contains "./app/_config/routes.yml"
  assert_output_contains "./app/lang/en.yml"
  assert_output_not_contains "node_modules"
}

@test "yaml-lint: root .yamllint.yaml overrides the default config file" {
  make_tool yamllint YAMLLINT
  mkdir -p "$TESTDIR/project/app/_config"
  touch "$TESTDIR/project/app/_config/routes.yml" "$TESTDIR/project/.yamllint.yaml"
  run_cmd yaml-lint
  assert_status 0
  assert_output_contains "--config-file .yamllint.yaml"
}

# --- composer-validate --------------------------------------------------------

@test "composer-validate: missing composer.json exits 125 with notice" {
  run_cmd composer-validate
  assert_status 125
  assert_output_contains "Notice: no composer.json found, skipping composer validate."
}

@test "composer-validate: runs composer validate --no-check-publish" {
  touch "$TESTDIR/project/composer.json"
  run_cmd composer-validate
  assert_status 0
  assert_output_contains "COMPOSER_ARGS: validate --no-check-publish"
}

@test "composer-validate: passes extra arguments through" {
  touch "$TESTDIR/project/composer.json"
  run_cmd composer-validate --strict
  assert_status 0
  assert_output_contains "COMPOSER_ARGS: validate --no-check-publish --strict"
}

@test "composer-validate: composer not available exits 127 with hint" {
  touch "$TESTDIR/project/composer.json"
  cd "$TESTDIR/project"
  # sanitized PATH: CI runners and dev machines have composer installed globally
  run -127 env PATH="$TESTDIR/cleanbin" bash "$CMD/composer-validate"
  assert_output_contains "Error: composer is not available in the web container."
}

@test "composer-validate: validation failure is propagated" {
  touch "$TESTDIR/project/composer.json"
  printf '#!/usr/bin/env bash\necho "COMPOSER_ARGS: $*" >&2\nexit 1\n' > "$TESTDIR/bin/composer"
  chmod +x "$TESTDIR/bin/composer"
  run_cmd composer-validate
  assert_status 1
  assert_output_contains "COMPOSER_ARGS: validate --no-check-publish"
}

# --- drift-check --------------------------------------------------------------

@test "drift-check: missing vendor/bin/drift-checker exits 127 with install hint" {
  run_cmd_127 drift-check
  assert_output_contains "Error: drift-checker is not installed."
  assert_output_contains "composer require --dev atwx/drift-checker"
}

@test "drift-check: missing .gold-profile.yml exits 125 with notice" {
  make_bin vendor/bin/drift-checker DRIFT-CHECKER
  cd "$TESTDIR/project"
  run -125 bash "$CMD/drift-check"
  assert_output_contains "no .gold-profile.yml found"
}

@test "drift-check: passes arguments to vendor/bin/drift-checker" {
  make_bin vendor/bin/drift-checker DRIFT-CHECKER
  touch "$TESTDIR/project/.gold-profile.yml"
  run_cmd drift-check --compact
  assert_status 0
  assert_output_contains "DRIFT-CHECKER ARGS: --project-dir"
  assert_output_contains "--compact"
}
