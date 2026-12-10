#!/usr/bin/env bats

bats_require_minimum_version 1.5.0

# Unit tests for commands/host/* (host-level ddev commands). No DDEV required:
# the "ddev" binary is stubbed. Run locally from the add-on root directory:
#   bats ./tests/host-commands.bats
# The tests also run in CI via `bats tests`, so they must not carry the `release` tag.

setup() {
  export DIR="$(cd "$(dirname "${BATS_TEST_FILENAME}")/.." >/dev/null 2>&1 && pwd)"
  export CMD="$DIR/commands/host"
  export TESTDIR="$(mktemp -d "${TMPDIR:-/tmp}/host-commands.XXXXXX")"
  mkdir -p "$TESTDIR/bin" "$TESTDIR/project"

  # Stub "ddev": echoes its arguments
  cat > "$TESTDIR/bin/ddev" <<'EOF'
#!/usr/bin/env bash
echo "DDEV ARGS: $*"
EOF
  chmod +x "$TESTDIR/bin/ddev"
  export PATH="$TESTDIR/bin:$PATH"
}

teardown() {
  rm -rf "$TESTDIR"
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

# --- db-snap ------------------------------------------------------------------

@test "db-snap without args: creates timestamped snapshot named snap-<dir>-<date>-<id>" {
  cd "$TESTDIR/project"
  run bash "$CMD/db-snap"
  assert_status 0
  [[ "$output" =~ DDEV\ ARGS:\ snapshot\ --name\ snap-project-[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9a-f]{4} ]] || {
    echo "unexpected snapshot name in: $output" >&3; return 1; }
  assert_output_contains "stored in .ddev/db_snapshots/"
  assert_output_contains "Restore with: ddev db-snap restore snap-project-"
}

@test "db-snap: project name is read from .ddev/config.yaml" {
  mkdir -p "$TESTDIR/project/.ddev"
  printf 'name: my-site\ntype: silverstripe\n' > "$TESTDIR/project/.ddev/config.yaml"
  cd "$TESTDIR/project"
  run bash "$CMD/db-snap"
  assert_status 0
  [[ "$output" =~ snap-my-site-[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9a-f]{4} ]] || {
    echo "unexpected snapshot name in: $output" >&3; return 1; }
}

@test "db-snap with custom name: creates snapshot with that name" {
  cd "$TESTDIR/project"
  run bash "$CMD/db-snap" before-migration
  assert_status 0
  assert_output_contains "DDEV ARGS: snapshot --name before-migration"
  assert_output_contains "Restore with: ddev db-snap restore before-migration"
}

@test "db-snap list: lists snapshots" {
  cd "$TESTDIR/project"
  run bash "$CMD/db-snap" list
  assert_status 0
  assert_output_contains "DDEV ARGS: snapshot --list"
}

@test "db-snap restore <name>: restores the snapshot" {
  cd "$TESTDIR/project"
  run bash "$CMD/db-snap" restore before-migration
  assert_status 0
  assert_output_contains "DDEV ARGS: snapshot restore before-migration"
}

@test "db-snap restore without name: usage error, exit 1" {
  cd "$TESTDIR/project"
  run bash "$CMD/db-snap" restore
  assert_status 1
  assert_output_contains "Usage: ddev db-snap restore <name>"
}

@test "db-snap cleanup: runs ddev snapshot --cleanup" {
  cd "$TESTDIR/project"
  run bash "$CMD/db-snap" cleanup
  assert_status 0
  assert_output_contains "DDEV ARGS: snapshot --cleanup"
}

@test "db-snap cleanup -y: passes -y through to skip the confirmation prompt" {
  cd "$TESTDIR/project"
  run bash "$CMD/db-snap" cleanup -y
  assert_status 0
  assert_output_contains "DDEV ARGS: snapshot --cleanup -y"
}

@test "db-snap --help: prints usage" {
  cd "$TESTDIR/project"
  run bash "$CMD/db-snap" --help
  assert_status 0
  assert_output_contains "db-snap restore <name>"
  assert_output_contains "snap-<project>-YYYY-MM-DD-xxxx"
}
