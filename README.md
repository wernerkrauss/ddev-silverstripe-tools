# ddev-silverstripe-tools

[![add-on registry](https://img.shields.io/badge/DDEV-Add--on_Registry-blue)](https://addons.ddev.com/wernerkrauss/ddev-silverstripe-tools)
[![tests](https://github.com/wernerkrauss/ddev-silverstripe-tools/actions/workflows/tests.yml/badge.svg?branch=main)](https://github.com/wernerkrauss/ddev-silverstripe-tools/actions/workflows/tests.yml?query=branch%3Amain)
[![last commit](https://img.shields.io/github/last-commit/wernerkrauss/ddev-silverstripe-tools)](https://github.com/wernerkrauss/ddev-silverstripe-tools/commits)
[![release](https://img.shields.io/github/v/release/wernerkrauss/ddev-silverstripe-tools)](https://github.com/wernerkrauss/ddev-silverstripe-tools/releases/latest)
[![License](https://img.shields.io/github/license/wernerkrauss/ddev-silverstripe-tools)](LICENSE)

Reusable DDEV commands and optional project startup tooling for Silverstripe projects.

## Install

```bash
ddev add-on get wernerkrauss/ddev-silverstripe-tools --version v0.1.0
```

For local development:

```bash
ddev add-on get ~/dev/ddev-silverstripe-tools
```

The add-on installs project-specific commands into `.ddev/commands/web/` and records its version in
`.ddev/addon-metadata/`. Commit both the metadata and the installed project files.

## Update

Install a newer released tag again:

```bash
ddev add-on get wernerkrauss/ddev-silverstripe-tools --version v0.2.0
```

Review the resulting `.ddev` diff before committing it.

## Optional start hook

The add-on installs the hook disabled when `DDEV_SILVERSTRIPE_AUTO_START` is not set. Set it to `true` in a
project-specific DDEV config file to enable the hook:

```yaml
web_environment:
  - DDEV_SILVERSTRIPE_AUTO_START=true
  - DDEV_SILVERSTRIPE_AUTO_FRONTEND=true
```

The hook then creates `silverstripe-cache/` in the project root (unless `DDEV_SILVERSTRIPE_CHECK_CACHE_DIR=false`),
runs Composer installation, Silverstripe build, and optionally the frontend build after DDEV starts.
When `DDEV_SILVERSTRIPE_THEME_PATH` is set to a theme directory, `yarn build` runs in that directory. If the variable
is empty or set to `/`, the build runs in the webroot.
Do not enable it for projects where startup should remain fast or where builds require a separate workflow.

When the variable is unset or set to `false`, the hook exits immediately and does not run `composer install`, the
Silverstripe build, or the optional frontend build.

For frontend formatting, configure the theme path in the project:

```yaml
web_environment:
  - DDEV_SILVERSTRIPE_THEME_PATH=themes/example
```

Without this variable, the PHP lint command skips the optional Prettier check.

## Commands

All commands run inside the web container and are available as `ddev <command>` after installation. Unless noted
otherwise, additional arguments are passed to the underlying tool.

### Silverstripe maintenance

| Command | Description |
| --- | --- |
| `ddev build` | Builds the Silverstripe database and flushes the configuration. Silverstripe 6 uses `sake db:build --flush`; older versions use `dev/build flush`. The command prefers the project-local `vendor/bin/sake` and falls back to a globally available `sake`. The Silverstripe version is detected via the shared helper in `lib/silverstripe.sh` (see `ddev ss-version`). |
| `ddev flush` | Flushes the Silverstripe cache without rebuilding the database (`sake dev/build flush=1`). Prefers the project-local `vendor/bin/sake`, falls back to a global `sake`; exits `127` when neither exists. |
| `ddev ss-version` | Prints the major version of the installed `silverstripe/framework` (e.g. `6`), detected via `composer show`. Exits with code `127` when the version cannot be determined. |
| `ddev tinker` | Opens the interactive Silverstripe shell provided by `pstaender/sshell`. The package must be installed in the project as `vendor/bin/ssshell`. |

### Tests and static analysis

| Command | Description |
| --- | --- |
| `ddev phpunit [--flush] [args]` | Runs the project’s `vendor/bin/phpunit` with an unlimited PHP memory limit and the default DDEV/Silverstripe test database credentials (`root`/`root`). Without arguments, it scans for `phpunit.xml`/`phpunit.xml.dist` (project root first, then subdirectories) and passes the first match via `--configuration`. If no configuration file is found, it prints a notice and exits with code `125` (shown as SKIP by `ddev ci`). With `--flush`, it flushes the Silverstripe cache before the tests run: on Silverstripe 6+ it sets `SS_PHPUNIT_FLUSH=1` ([docs](https://docs.silverstripe.org/en/6/developer_guides/testing/#caching)); on older versions it appends the `flush=1` CLI parameter (`'' flush=1`, [docs](https://docs.silverstripe.org/en/5/developer_guides/testing/#caching)). The flag is consumed by the wrapper and not passed to PHPUnit as-is. |
| `ddev stan [args]` | Runs the project’s `vendor/bin/phpstan`. |
| `ddev rector [args]` | Runs the project’s `vendor/bin/rector`. Use `ddev rector --dry-run` to inspect proposed changes. |
| `ddev jack [args]` | Runs `vendor/bin/jack` (Deprecated: Use `ddev check-outdated-dependencies` instead) or falls back to `vendor/bin/swiss-knife`. |
| `ddev check-outdated-dependencies [args]` | Checks for outdated Composer dependencies using `rector/swiss-knife` (`vendor/bin/swiss-knife check-outdated-dependencies`). |
| `ddev drift-check [args]` | Checks the project against the declared Gold ideal state (`atwx/drift-checker`). Requires `composer require --dev atwx/drift-checker` and a `.gold-profile.yml` in the project root. Exits `127` when the binary is missing, `125` when no `.gold-profile.yml` is present. |

### Code quality and formatting

| Command | Description |
| --- | --- |
| `ddev lint [phpcs-args]` | Runs PHP_CodeSniffer. If `DDEV_SILVERSTRIPE_THEME_PATH` is configured, it also checks the theme with Prettier. |
| `ddev yaml-lint [yamllint-args]` | Lints `_config` and `lang` YAML files in the project and its modules. Duplicate keys are errors. |
| `ddev fix` | Fixes PHP formatting with `vendor/bin/phpcbf` and formats the configured theme with Prettier. This changes files. |
| `ddev prettier [check\|write]` | Checks or formats `src/**/*.{js,css,scss}` below `DDEV_SILVERSTRIPE_THEME_PATH` using the theme’s Yarn/Prettier installation. The default is `check`. |
| `ddev check-cache-dir` | Checks that `silverstripe-cache/` exists in the project root. When the directory is missing, Silverstripe writes its cache to the system temp directory (`/tmp`) instead. Exit codes: `0` = directory exists, `124` = missing (notice only), `125` = check disabled via `DDEV_SILVERSTRIPE_CHECK_CACHE_DIR=false`. |
| `ddev ci [--flush] [phpunit-args]` | Runs the standard project checks in sequence: PHPUnit, cache directory (notice only, never fails), PHP/frontend linting, YAML linting, PHPStan, Rector (dry-run), composer validate, and check-outdated-dependencies. Arguments are forwarded to `ddev phpunit`; `--flush` is passed through and flushes the Silverstripe cache before the tests (`SS_PHPUNIT_FLUSH=1`). |
| `ddev composer-validate [args]` | Validates the project’s `composer.json` via `composer validate --no-check-publish`. Additional arguments (e.g. `--strict`) are passed through. |

### Deployment and packaging

| Command | Description |
| --- | --- |
| `ddev sspak [args]` | Runs Silverstripe’s `sspak`. If it is not available globally, the command installs `silverstripe/sspak:dev-master` via Composer before running it. Note: sspak has file size limits on large archives — prefer `ddev ssbak`. |
| `ddev ssbak [args]` | Runs [ssbak](https://github.com/axllent/ssbak) (SSPak-compatible backup/restore tool written in Go, no file size limits, supports Silverstripe 3–6). The binary is installed from the GitHub releases on first run. |
| `ddev backup-live` | Creates a fresh `.sspak` backup on the live server via ssh (ssbak preferred, sspak fallback with a size-limit warning) and prints its path. Webroot defaults to `<DEPLOY_PATH>/current` (Deployer layout). |
| `ddev pull-live [--fresh]` | Pulls the latest `.sspak` backup from the live server and imports database + assets locally (see below). With `--fresh`, a new backup is created on the live server first (`ddev backup-live`). |

### Pulling a backup from the live server

`ddev pull-live` ssh-es into the live server, checks that a backup tool is installed there (prefers `ssbak`,
falls back to `sspak` — it complains and exits `127` when neither is present), copies the newest `.sspak` from the
backup directory into `.ddev/sspak/`, and imports database + assets locally with `ddev ssbak` (or `ddev sspak` when
ssbak is unavailable). Configure it per project:

```yaml
web_environment:
  - DDEV_SILVERSTRIPE_LIVE_SSH=deploy@live.example.com
  - DDEV_SILVERSTRIPE_LIVE_DEPLOY_PATH=/var/www/example.com   # optional if BACKUP_DIR is set
  - DDEV_SILVERSTRIPE_LIVE_BACKUP_DIR=/var/www/example.com/sspak  # default: <DEPLOY_PATH>/sspak
  - DDEV_SILVERSTRIPE_LIVE_WEBROOT=/var/www/example.com/current  # optional, default: <DEPLOY_PATH>/current
```

The web container does not contain your private keys physically — run `ddev auth ssh` once on the host (valid until
`ddev poweroff`) and ssh/scp from inside the container will use your host keys via the ddev-ssh-agent.

The typical flow is `ddev pull-live --fresh`: it runs `ddev backup-live` on the server first, then copies and
imports the new `.sspak`. To have backups available without a manual run, add a cron job on the live server, e.g.:

```cron
0 3 * * * cd /var/www/example.com/current && /usr/local/bin/ssbak save . /var/www/example.com/sspak/nightly-$(date +\%Y-\%m-\%d).sspak
```

### Special configuration and behaviour

- `DDEV_SILVERSTRIPE_THEME_PATH` is required by `ddev prettier` and enables the optional frontend check in `ddev lint`.
- `DDEV_SILVERSTRIPE_CHECK_CACHE_DIR=false` disables the `silverstripe-cache/` check in `ddev check-cache-dir` and
  `ddev ci` (reported as SKIP). Set it in the project's DDEV config:

  ```yaml
  web_environment:
    - DDEV_SILVERSTRIPE_CHECK_CACHE_DIR=false
  ```

- `ddev fix` always invokes Prettier, so it requires `DDEV_SILVERSTRIPE_THEME_PATH` even when only PHP formatting is needed.
- Commands fail early with a clear error and installation hint when their required project-local binary is missing (exit code 127). The exception is `ddev sspak`,
  which installs its global binary automatically.
- `ddev phpunit` without arguments exits with code 125 (skipped, after printing a notice) when no `phpunit.xml`/`phpunit.xml.dist` exists in the project.
- `ddev ci` is a convenience wrapper around the other checks, including Silverstripe YAML linting; it runs all checks, treats uninstalled tools (exit code 127) and skipped checks (exit code 125) as skipped, collects their statuses, and outputs a summary at the end.

### Host-level commands

These commands run on the host (not inside the web container) via `commands/host/`:

| Command | Description |
| --- | --- |
| `ddev db-snap [name]` | Creates a ddev database snapshot and prints the restore hint. Without a name it uses `snap-<project>-YYYY-MM-DD-xxxx` (project name from `.ddev/config.yaml`, 4-hex-digit id). Snapshots are stored compressed in `.ddev/db_snapshots/`. Subcommands: `ddev db-snap <name>` (create with custom name), `ddev db-snap list` (list), `ddev db-snap restore <name>` (restore), `ddev db-snap cleanup [-y]` (delete snapshots via `ddev snapshot --cleanup`). See `ddev snapshot --help` and the official docs: [commands reference](https://docs.ddev.com/en/stable/users/usage/commands/#snapshot) and [database management](https://docs.ddev.com/en/stable/users/usage/database-management/). |

## Local development vs. CI

The `ddev` commands from this add-on run **locally** in the ddev web container. GitHub Actions does not use ddev:
projects run the reusable CI workflow
[`reusable-silverstripe-ci.yml`](https://github.com/wernerkrauss/netwerkstatt-deploy-action/blob/main/.github/workflows/reusable-silverstripe-ci.yml)
from `wernerkrauss/netwerkstatt-deploy-action`, which reads only `php_version` from `.ddev/config.yaml`, sets up
PHP on the runner, and executes the tools directly (`vendor/bin/sake db:build --flush`, `vendor/bin/phpunit`,
`phpcs`, `phpstan`, ...):

```yaml
jobs:
  ci:
    uses: wernerkrauss/netwerkstatt-deploy-action/.github/workflows/reusable-silverstripe-ci.yml@v1.3.0
    with:
      database_image: mariadb:10.4
      theme_directory: themes/example
      run_phpunit: true
      run_phpcs: true
      run_phpstan: true
      run_rector: true
```

| Local (ddev) | CI (reusable workflow) |
| --- | --- |
| `ddev ci` | the `ci` job of the reusable workflow |
| `ddev phpunit` / `ddev ci` | `run_phpunit: true` → `sake db:build --flush` + `vendor/bin/phpunit` |
| `ddev phpunit --flush` / `ddev ci --flush` | `db:build --flush` runs before the tests; to also flush the test cache use `SS_PHPUNIT_FLUSH=1` (SS6) or the `flush=1` CLI parameter (SS5/4) — could be added as a `phpunit_flush` input in the deploy-action repo |
| `ddev lint` | `run_phpcs: true` |
| `ddev stan` | `run_phpstan: true` |
| `ddev rector --dry-run` | `run_rector: true` |
| `ddev build` | the `sake db:build --flush` step |

Exception: this add-on's own test suite (`.github/workflows/tests.yml`) does use ddev in CI via
`ddev/github-action-add-on-test`, because it tests the add-on installation itself.

## Development

### Running the tests

The add-on ships bats test suites in `tests/`. The unit tests (`tests/phpunit-command.bats`, `tests/web-commands.bats`)
stub `php`, `composer`, `jq`, `yarn`, and the project-local binaries, so they run without DDEV — only bats-core is
required:

```bash
brew install bats-core   # Linux: apt install bats
bats tests/phpunit-command.bats tests/web-commands.bats
```

`tests/test.bats` validates the add-on installation inside a real DDEV project, so it additionally needs Docker and
DDEV locally plus the bats libraries:

```bash
brew install ddev bats-core bats-assert bats-file bats-support
bats ./tests/test.bats --filter-tags '!release'
```

CI runs `bats tests --filter-tags '!release'` on every push and pull request (see `.github/workflows/tests.yml`).

### Linting locally

Run the same checks as the `lint` workflow (see `.github/workflows/lint.yml`) before pushing:

```bash
# ShellCheck on commands/ (CI scans ./commands)
shellcheck commands/web/*

# yamllint on the whole repository with the project config
yamllint -c .yamllint.yaml .

# markdownlint on the root *.md files with the project config
npx --yes markdownlint-cli --config .markdownlint.yaml '*.md'
```

Install the tools with `brew install shellcheck yamllint markdownlint-cli` on macOS, or with
`sudo apt install shellcheck yamllint` and `npm install -g markdownlint-cli` (or just `npx`) on Ubuntu/WSL;
yamllint is also available via `pipx install yamllint`.
