# AGENTS.md

## Project Overview

`ddev-silverstripe-tools` is a DDEV add-on providing custom DDEV web commands and optional startup hooks tailored for Silverstripe CMS projects.

### Key Objectives & Architecture

- **Non-intrusive container commands**: Implements wrapper commands in `commands/web/` that execute standard PHP and Silverstripe CLI tools inside the DDEV `web` container.
- **Fail-safe & Missing Binary Detection**: Commands check for project-local binaries (`vendor/bin/*`) and exit with code `127` (`Command not found`) and actionable installation instructions (including Packagist URLs) when a tool is not installed.
- **Aggregated CI Tooling (`ddev ci`)**: Runs a suite of quality checks (PHPUnit, PHPCS / Prettier, Rector, PHPStan, Outdated Dependencies) with formatted ANSI output, skips uninstalled tools gracefully without failing the suite, and prints a final status report.
- **Optional Start Hooks**: Configured via `config.netwerkstatt-tools.yaml`, allowing automated `composer install`, `ddev build`, and frontend asset building (Yarn) if enabled through environment variables.

---

## Directory Structure

- `lib/silverstripe.sh`: Shared helper sourced by the command scripts (`ss_framework_version` / `ss_major_version`,
  detected via `composer show silverstripe/framework` + `jq`); installed to `.ddev/lib/`.
- `commands/host/`: Bash scripts installed as DDEV host commands (run on the host, not in a container):
  - `db-snap`: Wraps `ddev snapshot` with timestamped names (`snap-<project>-YYYY-MM-DD-xxxx`, project name from
    `.ddev/config.yaml`); subcommands `list`, `restore <name>`, `cleanup [-y]` (→ `ddev snapshot --cleanup`).
    Snapshots live in `.ddev/db_snapshots/`; official docs: `ddev snapshot --help` and the
    [commands reference](https://docs.ddev.com/en/stable/users/usage/commands/#snapshot)
- `commands/web/`: Bash scripts installed as DDEV web commands:
  - `build`: Runs Silverstripe `sake` (`db:build --flush` for SS6, `dev/build flush` otherwise; version via `lib/silverstripe.sh`).
  - `flush`: Flushes the Silverstripe cache via `sake dev/build flush=1` (project-local sake first, global fallback, exit `127` when missing).
  - `check-cache-dir`: Verifies `silverstripe-cache/` exists in the project root (exit `0` = exists, `124` = missing,
    `125` = disabled via `DDEV_SILVERSTRIPE_CHECK_CACHE_DIR=false`); `ddev ci` reports it as NOTICE, never FAILED.
  - `check-outdated-dependencies`: Checks for outdated dependencies via `rector/swiss-knife` (with fallback to `rector/jack breakpoint`).
  - `ci`: Runs full CI check suite (PHPUnit, cache directory, Lint, Rector dry-run, PHPStan, Outdated dependencies)
    with summary table. The cache directory check is a NOTICE and never fails the suite. Arguments are forwarded to
    `phpunit`; `--flush` is passed through (SS6+: `SS_PHPUNIT_FLUSH=1`, older: `flush=1` parameter).
  - `composer-validate`: Validates the project's `composer.json` via `composer validate --no-check-publish`; skips
    with exit code `125` when no `composer.json` exists.
  - `fix`: Formats PHP code with `phpcbf` and frontend code with Prettier.
  - `jack`: Backward-compatibility wrapper for `rector/jack` and `rector/swiss-knife`.
  - `lint`: Lints PHP code using `phpcs` and frontend code via Prettier if theme path is configured.
  - `phpunit`: Runs `vendor/bin/phpunit` with Silverstripe DB credentials and unlimited memory. Without arguments it
    scans for `phpunit.xml`/`phpunit.xml.dist` (root first, then subdirectories) and passes the first match via
    `--configuration`; if none is found it prints a notice and exits with code `125` (skipped). The wrapper's own
    `--flush` flag flushes the Silverstripe cache before tests and is stripped before invoking PHPUnit: on SS6+ it
    sets `SS_PHPUNIT_FLUSH=1`, on older versions it appends the `flush=1` CLI parameter (version via
    `lib/silverstripe.sh`).
  - `ss-version`: Prints the major version of the installed `silverstripe/framework` (exit `127` when undetectable).
  - `prettier`: Runs Prettier check/write within the configured theme path.
  - `rector`: Runs `vendor/bin/rector`.
  - `sspak`: Runs or auto-installs Silverstripe's `sspak` utility.
  - `ssbak`: Runs `ssbak` (axllent/ssbak, SSPak-compatible Go binary without sspak's size limits); installs it from
    GitHub releases on first run (`SSBAK_BIN` overrides the install path, default `/usr/local/bin/ssbak`).
  - `backup-live`: Creates a fresh `.sspak` on the live server via ssh (ssbak preferred, sspak fallback with size
    warning; exit `127` when no backup tool is installed remotely) and prints the file path.
  - `pull-live [--fresh]`: Pulls the latest `.sspak` from the live server via ssh/scp and imports db + assets locally
    (ssbak preferred, sspak fallback). `--fresh` runs `backup-live` first. Configured via
    `DDEV_SILVERSTRIPE_LIVE_SSH`, `DDEV_SILVERSTRIPE_LIVE_BACKUP_DIR` / `DDEV_SILVERSTRIPE_LIVE_DEPLOY_PATH` /
    `DDEV_SILVERSTRIPE_LIVE_WEBROOT` (default `<DEPLOY_PATH>/current`). Requires `ddev auth ssh` on the host.
    Shared live-server helpers (`live_ssh_target`, `live_backup_dir`, `live_webroot`, `remote_backup_tool`) live in
    `lib/silverstripe.sh`.
  - `stan`: Runs `vendor/bin/phpstan` using project-specific config.
  - `tinker`: Runs Silverstripe interactive shell (`ssshell`).
- `config.netwerkstatt-tools.yaml`: DDEV configuration providing the optional `post-start` hook.
- `install.yaml`: DDEV add-on manifest listing files to be copied into `.ddev/`.
- `tests/`: Bats test suites (excluded from release tarballs via `.gitattributes`). `test.bats` validates the add-on
  installation via DDEV in CI; `phpunit-command.bats` and `web-commands.bats` unit-test the `commands/web/*` scripts
  without DDEV and also run in the `bats tests` CI job.
- `README.md`: User documentation on installation, usage, and environment variables.

---

## Environment Variables

- `DDEV_SILVERSTRIPE_AUTO_START`: Enables the `post-start` hook (`composer install`, `ddev build`).
- `DDEV_SILVERSTRIPE_AUTO_FRONTEND`: Triggers `yarn build` in the `post-start` hook if enabled.
- `DDEV_SILVERSTRIPE_THEME_PATH`: Specifies the theme directory path for Prettier formatting and frontend build commands.
- `DDEV_SILVERSTRIPE_CHECK_CACHE_DIR`: Set to `false` to disable the `silverstripe-cache/` check
  (`ddev check-cache-dir` exits `125`, `ddev ci` reports SKIP) and the cache-dir creation in the post-start hook.
- `DDEV_SILVERSTRIPE_LIVE_SSH` / `DDEV_SILVERSTRIPE_LIVE_BACKUP_DIR` / `DDEV_SILVERSTRIPE_LIVE_DEPLOY_PATH` /
  `DDEV_SILVERSTRIPE_LIVE_WEBROOT`: Configure `ddev backup-live` / `ddev pull-live` (live server ssh target,
  backup dir, deploy path, webroot default `<DEPLOY_PATH>/current`).

---

## Conventions & Development Guidelines

- **Bash Script Standards**: All command scripts use `set -euo pipefail`.
- **Exit Code Convention**:
  - Missing project dependencies/binaries must return exit code `127` with helpful stderr messages.
  - Checks with nothing to run (e.g. `phpunit` without a `phpunit.xml`/`phpunit.xml.dist`) return exit code `125`
    (`Skipped`) after printing a notice; `ddev ci` reports these as SKIP.
  - Actual check/test failures return standard non-zero exit codes (usually `1`).
- **Add-on File List**: Any new or removed command scripts in `commands/web/` must be synchronized with `install.yaml` under `project_files`.
- **Tests live in the repository**: New behavior must be covered by tests committed under `tests/` as bats files
  (see `tests/test.bats` and `tests/phpunit-command.bats`) — never only in scratchpads or temp directories. Tests
  that do not need DDEV should run standalone (`bats tests/<file>.bats`) and must not carry the `release` tag, so
  they run in the `bats tests` CI job. Files under `tests/` are excluded from release tarballs via `.gitattributes`
  (`export-ignore`) and therefore do not need to be listed in `install.yaml`.
- **Run CI checks locally before pushing**: Before every push, run the linters from `.github/workflows/lint.yml`
  locally (ShellCheck on `commands/`, yamllint with `.yamllint.yaml`, markdownlint with `.markdownlint.yaml` on
  `*.md` — exact commands in the README "Development" section) and the DDEV-free unit tests
  (`bats tests/phpunit-command.bats tests/web-commands.bats`). The full `bats tests` run including `tests/test.bats`
  needs DDEV and Docker and runs in CI.

---

## Changelog Guidelines

- The project uses a `CHANGELOG.md` following the [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) format.
- Adhere to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).
- **External Contributors**: Always mention external contributors (non-Dependabot) with their GitHub handle (e.g., `(thanks to [@username](https://github.com/username))`).
- **Issue Tracking**: Check if a commit fixes an issue (look for "fixes #123" or similar in commit messages) and link it in the changelog.
- **Breaking Changes**: Clearly mark breaking changes and mention any incompatibilities (e.g., with specific `rector/rector` versions).
- **Language**: Changelog entries must be written in English.
- **Line Length**: Ensure lines in `CHANGELOG.md` do not exceed 120 characters.

---

## Release Process

When preparing and publishing a new release:

1. **Update `CHANGELOG.md`**:
   - Move entries from `[Unreleased]` to a new version section: `## [X.Y.Z] - YYYY-MM-DD`.
   - Update diff links at the bottom (`[Unreleased]`, `[X.Y.Z]`).
   - Keep an empty `## [Unreleased]` section at the top.
   - Verify line length does not exceed 120 characters.
2. **Commit changes**:
   - Create a commit for the release: `git commit -m "Release vX.Y.Z"` (include co-author if required).
3. **Tag the release**:
   - Create a Git tag for the version: `git tag vX.Y.Z`.
4. **Push commits and tags**:
   - Push the release commit and tags: `git push origin main --tags`.
5. **Create GitHub Release** (optional/recommended):
   - Create a GitHub Release using the tag `vX.Y.Z` and copy release notes from `CHANGELOG.md`.

---

## References & DDEV Add-on Standards

- **DDEV Add-on Template**: [ddev/ddev-addon-template](https://github.com/ddev/ddev-addon-template)
- **DDEV Add-on Maintenance Guide**: [DDEV Blog: Add-on Maintenance Guide](https://ddev.com/blog/ddev-add-on-maintenance-guide/)
- **Recommended Tools & Practices**:
  - Add-on Update Checker: `curl -fsSL https://ddev.com/s/addon-update-checker.sh | bash` to check conformity with the official DDEV add-on template.
  - GitHub Actions CI matrix with Bats tests (`tests/test.bats`) for validating `ddev add-on get` and command execution.
  - Linters: ShellCheck for bash scripts, markdownlint for docs, and yamllint for configuration files.
  - Dependabot / auto-merge workflows for keeping GitHub Actions updated.
