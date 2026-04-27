<p align="center">
  <h1 align="center">🚀 macos-frontend-dev-setup</h1>
</p>

<p align="center">
  <img src="docs/brand.webp" alt="macos-frontend-dev-setup Logo" width="200">
</p>

<p align="center">
  <strong>Install & audit a macOS frontend dev environment (mfds)</strong>
</p>

<p align="center">
  <a href="#-features">✨ Features</a> •
  <a href="#-installation">🔧 Installation</a> •
  <a href="#-usage">📖 Usage</a> •
  <a href="#-repository-layout">🗂️ Repository Layout</a> •
  <a href="#-customization">⚙️ Customization</a> •
  <a href="#-license">📄 License</a>
</p>

<p align="center">
  <a href="https://github.com/jarvislin94/macos-frontend-dev-setup/blob/main/LICENSE">
    <img src="https://img.shields.io/github/license/jarvislin94/macos-frontend-dev-setup" alt="License">
  </a>
  <img src="https://img.shields.io/badge/platform-macOS-lightgrey" alt="Platform">
  <img src="https://img.shields.io/badge/shell-bash-4EAA25" alt="Shell">
  <img src="https://img.shields.io/badge/macOS-Monterey%20|%20Ventura%20|%20Sonoma-blue" alt="macOS">
</p>

_[中文文档](README.md) | English_

---

## ✨ Features

`macos-frontend-dev-setup` (aka **mfds**) helps you quickly set up a macOS frontend development environment and generate an audit report for troubleshooting and migration.

- 🚀 **Install**: install packages/apps/configs in a modular way
- 🔍 **Audit**: export a snapshot report of your current machine
- 🧱 **Modular**: organize install sources under `modules/` for team maintenance

## 🔧 Installation

Clone the repository and run:

```bash
git clone https://github.com/huguangju/macos-frontend-dev-setup.git
cd macos-frontend-dev-setup
chmod +x ./bin/mfds
```

## 📖 Usage

Entry point:

```bash
./bin/mfds doctor
./bin/mfds install
./bin/mfds audit
./bin/mfds self-test
./bin/mfds resume
```

### Export/apply migration config (export-config / apply-config)

This workflow is designed for: **old machine export → copy JSON → new machine dry-run → new machine apply**. It aims to reproduce the *reproducible* parts of your setup (brew + VS Code extensions + Node/pnpm strategy, etc.).

#### Old machine: export (export-config)

Run in the repository root on the old machine:

```bash
./bin/mfds export-config
```

By default it generates a single JSON file (example):
- `mfds-config-<hostname>-<timestamp>.json`

Or specify an output path:

```bash
./bin/mfds export-config --out mfds-config.json
```

You can also export a cleaned config directly (recommended for a fresh Mac):

```bash
./bin/mfds export-config --clean
```

If you prefer an explainable, review-first flow (generate a report + a proposed config, then confirm before writing the final `cleaned.json`), use `clean-config`:

```bash
./bin/mfds clean-config --file /path/to/mfds-config.raw.json
```

It generates:
- `<base>.clean-report.md`: human-readable suggestions report
- `<base>.clean-proposed.json`: proposed cleaned config (stable output)

Then it prompts whether to write:
- `<base>.cleaned.json`: final cleaned config (written only after confirmation)

For non-interactive mode (write `cleaned.json` directly):

```bash
./bin/mfds clean-config --file /path/to/mfds-config.raw.json --yes
```

> `--formulae-mode leaves|keep`: formulae cleaning strategy. Default `leaves` (uses `brew leaves` when available; falls back to keeping the original list if brew is unavailable). `keep` always preserves the original list.

Copy the generated JSON to the new machine (AirDrop/iCloud/drive/etc.).

#### New machine: dry-run → apply (apply-config)

1) Dry-run first (no installs, no system changes, no `~/.zshrc` writes):

```bash
./bin/mfds apply-config --file /path/to/mfds-config.json --dry-run
```

2) Then apply for real:

```bash
./bin/mfds apply-config --file /path/to/mfds-config.json
```

`mfds` will try to be idempotent (already-installed items will be skipped or reported as up-to-date). It also generates a manual checklist file:
- `mfds-manual-<timestamp>.md`: items under `/Applications` that cannot be reproduced automatically (reference only; does not block the automation)

#### Manual backup checklist (concise)

`export-config` does **not** export sensitive data or personal configs (Keychain, tokens, private keys, login states, etc.). Before migrating, back up/copy these items manually:

- SSH: `~/.ssh/` (at least `id_*`, `config`, `known_hosts`)
- Git: `~/.gitconfig` (and `~/.gitignore_global` if any)
- Shell: `~/.zshrc` (and `~/.zprofile` if any)
- VS Code user settings: `~/Library/Application Support/Code/User/` (settings/keybindings/snippets, etc.)
- npm: `~/.npmrc` (may include tokens; review/redact as needed)
- GPG: `~/.gnupg/` (if you sign commits)

See the spec for details: [/docs/superpowers/specs/2026-04-27-mfds-export-apply-config-design.md](docs/superpowers/specs/2026-04-27-mfds-export-apply-config-design.md)

- `doctor`: check prerequisites (Xcode Command Line Tools / Homebrew)
- `install`: run the installation flow (interactive profile/module selection)
- `audit`: generate audit artifacts (default output: `audit-output/`, runtime data: `~/.mfds/`)
- `self-test`: run a safe, read-only test suite (help/doctor/audit/default-modules dry-run). Exit `0` on success, `1` on failure (and points you to the log).
- `resume`: retry previously failed modules (reads `~/.mfds/state.json`, retries `failed` only)

`install` will change your system (install packages/apps and may append to `~/.zshrc`). If you want a safe preview first, run:

```bash
./bin/mfds install --dry-run
```

### Recommended workflow (migration / fresh setup)

- **Old Mac (before migration)**: run an audit first to snapshot your current machine

  ```bash
  ./bin/mfds audit
  ```

  Output goes to `audit-output/<timestamp>/` (e.g. `report.md`, `Brewfile`, apps/extensions lists). This is useful as a reference when migrating.

- **New Mac (after migration)**: check prerequisites, then install

  ```bash
  ./bin/mfds doctor
  ./bin/mfds install
  ```

  After the installation, you can run `audit` again to compare the differences between the two machines.

### Fresh Mac: from zero to usable (recommended)

1) Clone and make the entry script executable

```bash
git clone https://github.com/huguangju/macos-frontend-dev-setup.git
cd macos-frontend-dev-setup
chmod +x ./bin/mfds
```

2) Run self-test (read-only, no side effects)

```bash
./bin/mfds self-test
echo $?
```

3) Preview what would be installed (no side effects)

```bash
./bin/mfds install --dry-run
```

4) Do the real installation (start small)

- Install a single module first (e.g. only `frontend-runtime`) to validate Node manager + zshrc changes:
  - `./bin/mfds install` → `custom` → select `4`
- Or start with `min` to get productive quickly:
  - `./bin/mfds install` → `min`

5) If something fails, retry failed modules only

```bash
./bin/mfds resume
```

6) (Optional) Generate a post-install snapshot

```bash
./bin/mfds audit
```

### Node & pnpm

- **Node version manager**: during `mfds install`, if you include the `frontend-runtime` module, you will be asked to choose:
  - `fnm` (default, recommended)
  - `nvm` (optional)
- **pnpm**: enabled via **corepack** by default (see `/modules/scripts/pnpm.sh`)
  - If `corepack` is missing, your Node version is likely too old; prefer Node 16+ / 18+

### VS Code extensions (auto-install)

When you install the `ide` module, `mfds` will try to install VS Code extensions from:

- `modules/ide/vscode-extensions.recommended.txt` (installed by default)
- `modules/ide/vscode-extensions.optional.txt` (prompted; includes AI/theme/business-specific extensions)

Prerequisite: `code` command must be available in your terminal (VS Code: **Shell Command: Install 'code' command in PATH**).

### Troubleshooting

- `brew bundle` reports unknown/invalid options:
  - Your script version is outdated. `git pull` and retry.
- `code` command not found:
  - VS Code → `Cmd+Shift+P` → run `Shell Command: Install 'code' command in PATH`, then reopen terminal.
- Docker cask naming:
  - Prefer `cask "docker"` (Docker Desktop). Avoid `docker-desktop` (can be broken/conflicting on some versions).

### Shell script linting (ShellCheck)

This repo provides `make lint` to run ShellCheck against the scripts:

```bash
make lint
```

If ShellCheck is not installed on your machine, install it via Homebrew:

```bash
brew install shellcheck
```

## 🗂️ Repository Layout

```text
bin/                 # mfds entry script
modules/brewfiles/   # Homebrew Brewfiles (split by module)
modules/scripts/     # install/config scripts (split by module)
audit/               # audit scripts & rules
```

## ⚙️ Customization

### Profiles (presets)

`mfds install` ships with two profiles (you can also pick modules manually):

- `frontend-min`: minimal setup (default module set)
- `frontend-full`: full setup (includes more networking/container/productivity tools)

Profiles are just predefined module lists in `/bin/mfds` (`profile_min` / `profile_full`).

### Modules

- Module Brewfiles live in: `/modules/brewfiles/*.Brewfile`
- Module scripts live in: `/modules/scripts/*.sh`

Customize by adding/removing modules or editing the files above:

- `modules/brewfiles/` for Brewfiles
- `modules/scripts/` for scripts and orchestration

## 📄 License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.
