<p align="center">
  <h1 align="center">🚀 macos-frontend-dev-setup</h1>
</p>

<p align="center">
  <img src="docs/brand.webp" alt="macos-frontend-dev-setup Logo" width="200">
</p>

<p align="center">
  <strong>面向前端开发的 macOS 环境安装与审计（mfds）</strong>
</p>

<p align="center">
  <a href="#-特性">✨ 特性</a> •
  <a href="#-安装">🔧 安装</a> •
  <a href="#-使用方法">📖 使用方法</a> •
  <a href="#-仓库结构">🗂️ 仓库结构</a> •
  <a href="#-自定义">⚙️ 自定义</a> •
  <a href="#-许可证">📄 许可证</a>
</p>

<p align="center">
  <a href="https://github.com/jarvislin94/macos-frontend-dev-setup/blob/main/LICENSE">
    <img src="https://img.shields.io/github/license/jarvislin94/macos-frontend-dev-setup" alt="License">
  </a>
  <img src="https://img.shields.io/badge/platform-macOS-lightgrey" alt="Platform">
  <img src="https://img.shields.io/badge/shell-bash-4EAA25" alt="Shell">
  <img src="https://img.shields.io/badge/macOS-Monterey%20|%20Ventura%20|%20Sonoma-blue" alt="macOS">
</p>

_中文 | [English](README.en.md)_

---

## ✨ 特性

`macos-frontend-dev-setup`（简称 **mfds**）用于在 macOS 上快速搭建前端开发环境，并提供环境审计能力（输出报告，便于排查/复用）。

- 🚀 **安装**：按模块安装 Homebrew 包、应用与必要的脚本配置
- 🔍 **审计**：输出当前机器的软件与配置快照，便于迁移与对比
- 🧱 **模块化**：以 `modules/` 为核心组织安装内容，方便团队维护

## 🔧 安装

推荐直接克隆仓库后运行：

```bash
git clone https://github.com/huguangju/macos-frontend-dev-setup.git
cd macos-frontend-dev-setup
chmod +x ./bin/mfds
```

## 📖 使用方法

统一入口：

```bash
./bin/mfds doctor
./bin/mfds install
./bin/mfds audit
./bin/mfds self-test
./bin/mfds resume
```

### 导出/导入迁移配置（export-config / apply-config）

用于“旧机导出 → 拷贝 JSON → 新机预演 → 新机应用”，尽量把**可复现项**（brew + VS Code 扩展 + Node/pnpm 策略等）自动复刻到新机器。

#### 旧机器：导出配置（export-config）

在旧机器仓库根目录执行：

```bash
./bin/mfds export-config
```

默认会生成单文件 JSON（示例）：
- `mfds-config-<hostname>-<timestamp>.json`

也可以自定义输出路径：

```bash
./bin/mfds export-config --out mfds-config.json
```

也可以在导出时自动生成“净化版”配置（推荐在迁移新机时使用净化版）：

```bash
./bin/mfds export-config --clean
```

如果你希望先看到“净化建议/差异报告”，再确认是否产出最终的 `cleaned.json`，可以使用 `clean-config`：

```bash
./bin/mfds clean-config --file /path/to/mfds-config.raw.json
```

它会先生成：
- `<base>.clean-report.md`：净化建议报告（可解释）
- `<base>.clean-proposed.json`：建议的净化后配置（稳定输出）

然后在命令末尾询问是否生成：
- `<base>.cleaned.json`：确认后才会落盘的最终净化配置

需要全程非交互（直接生成 `cleaned.json`）时：

```bash
./bin/mfds clean-config --file /path/to/mfds-config.raw.json --yes
```

> `--formulae-mode leaves|keep`：formulae 净化策略。默认 `leaves`（优先使用 `brew leaves`；brew 不可用时会退回为保留原列表）；`keep` 则始终保持原列表不变。

将该 JSON 文件拷贝到新机器（例如 AirDrop/iCloud/网盘/内网等任意方式）。

#### 新机器：预演（dry-run）→ 应用（apply-config）

1) 先预演（不安装、不改系统、不写 `~/.zshrc`）：

```bash
./bin/mfds apply-config --file /path/to/mfds-config.json --dry-run
```

2) 确认无误后，再执行真实应用：

```bash
./bin/mfds apply-config --file /path/to/mfds-config.json
```

执行过程中会尽量幂等安装/配置（已安装项会跳过或提示 up-to-date）。同时会生成一份“手动处理清单”：
- `mfds-manual-<timestamp>.md`：列出无法自动复现的 `/Applications` 项（仅参考，不会阻塞自动流程）

#### 手动备份清单（精简）

`export-config` 不会打包敏感信息/个性化配置（例如 Keychain、token、私钥、登录态等）。迁移前建议在旧机**手动备份/复制**：

- SSH：`~/.ssh/`（至少 `id_*`、`config`、`known_hosts`）
- Git：`~/.gitconfig`（以及 `~/.gitignore_global` 若有）
- Shell：`~/.zshrc`（以及 `~/.zprofile` 若有）
- VS Code 用户设置：`~/Library/Application Support/Code/User/`（settings/keybindings/snippets 等）
- npm：`~/.npmrc`（可能包含 token，请自行甄别/脱敏）
- GPG：`~/.gnupg/`（若 commit 需要签名）

设计细节与完整清单见：[/docs/superpowers/specs/2026-04-27-mfds-export-apply-config-design.md](docs/superpowers/specs/2026-04-27-mfds-export-apply-config-design.md)

- `install` 会实际安装软件并可能修改 `~/.zshrc`。如果你想先预演（不修改系统），可以运行：
  ```bash
  ./bin/mfds install --dry-run
  ```

- 运行态数据默认写入 `~/.mfds/`，其中：
  - `~/.mfds/logs/`：每次运行的日志
  - `~/.mfds/state.json`：状态文件（v2），记录最后一次 install 的 `last_profile` / `last_modules`，以及每个模块的执行结果（`ok/failed/skipped`，含时间戳与可选错误信息）

- `doctor`：检查基础依赖（Xcode Command Line Tools / Homebrew）
- `install`：执行安装流程（交互式选择 profile / 模块）
- `audit`：生成审计产物（默认输出到 `audit-output/`，运行态数据写入 `~/.mfds/`）
- `self-test`：运行只读自检（依次执行 `help/doctor/audit/默认模块 dry-run`），每步输出 PASS/FAIL；全部通过则退出码为 0，否则为 1（并提示查看日志）
- `resume`：重试上次失败的模块（读取 `~/.mfds/state.json`，仅重试 `failed`）

### self-test（只读自检）

在你准备正式安装前，建议先跑一次自检，确认脚本与基础环境可用：

```bash
./bin/mfds self-test
```

特性：
- **非交互**、**无安装**、**不修改 `~/.zshrc`**（dry-run 不会执行 `brew bundle install`）
- 会生成一次审计输出：`audit-output/<timestamp>/...`
- 运行日志在：`~/.mfds/logs/<timestamp>.log`（失败时按提示查看）

### 推荐工作流（迁移/重装）

- **旧 Mac（迁移前）**：先跑一次审计，拿到当前环境快照与报告

  ```bash
  ./bin/mfds audit
  ```

  输出在 `audit-output/<timestamp>/`，包含 `report.md`、`Brewfile`、已安装应用/扩展等清单，适合留档/对比/迁移参考。

- **新 Mac（迁移后）**：先检查基础依赖，再执行安装

  ```bash
  ./bin/mfds doctor
  ./bin/mfds install
  ```

  安装完成后也可以再跑一次 `audit`，用于对比“新旧机器差异”。

### 新机从 0 到可用（推荐）

下面是一套“尽量可控、可回退”的新机流程（推荐照着做一遍）：

1) 克隆仓库并准备入口

```bash
git clone https://github.com/huguangju/macos-frontend-dev-setup.git
cd macos-frontend-dev-setup
chmod +x ./bin/mfds
```

2) 自检（只读、无副作用）

```bash
./bin/mfds self-test
echo $?
```

3) 预演安装（不修改系统）

```bash
./bin/mfds install --dry-run
```

4) 真实安装（建议先从最小范围开始）

- 只装一个模块（例如只装 `frontend-runtime`）用于验证写入 `~/.zshrc` / Node 管理器逻辑：
  - `./bin/mfds install` → `custom` → 选 `4`
- 或者先跑 `min`，确保“能开发”：
  - `./bin/mfds install` → `min`

5) 安装失败怎么办（渐进式继续）

若安装过程中某个模块失败，脚本会把结果写入 `~/.mfds/state.json`（v2）。你可以直接重试失败模块：

```bash
./bin/mfds resume
```

6) 安装后留档（可选但推荐）

```bash
./bin/mfds audit
```

这会生成 `audit-output/<timestamp>/`，可用于后续对比与迁移。

### Node 与 pnpm

- **Node 版本管理器**：`mfds install` 在安装 `frontend-runtime` 模块时，会提示选择
  - `fnm`（默认、推荐）
  - `nvm`（可选）
- **pnpm**：默认使用 **corepack** 启用/激活（见 `/modules/scripts/pnpm.sh`）
  - 若 `corepack` 不存在，通常表示 Node 版本过旧，建议使用 Node 16+ / 18+

### VS Code 扩展（自动安装）

当你安装 `ide` 模块时，脚本会尝试按清单自动安装 VS Code 扩展：

- `modules/ide/vscode-extensions.recommended.txt`：默认安装（偏完整）
- `modules/ide/vscode-extensions.optional.txt`：可选安装（包含 AI/主题/特定业务）

前提：你的终端里能运行 `code` 命令（在 VS Code 内执行 **Shell Command: Install 'code' command in PATH**）。

### 常见问题（Troubleshooting）

- `brew bundle` 报 unknown option：
  - 说明 Homebrew Bundle 的参数不兼容。请先 `git pull` 更新到最新脚本再试。
- `code` 命令找不到：
  - 打开 VS Code → `Cmd+Shift+P` → 执行 `Shell Command: Install 'code' command in PATH`，重开终端后再试。
- Docker cask 名称：
  - 建议使用 `cask "docker"`（Docker Desktop）。避免使用 `docker-desktop` 这个名称（在部分版本中会出现定义/冲突问题）。

### Shell 脚本 lint（ShellCheck）

仓库内置 `make lint`，用于对脚本做静态检查（ShellCheck）：

```bash
make lint
```

如果你的系统未安装 ShellCheck，可通过 Homebrew 安装：

```bash
brew install shellcheck
```

## 🗂️ 仓库结构

```text
bin/                 # mfds 入口脚本
modules/brewfiles/   # Homebrew Brewfile（按模块拆分）
modules/scripts/     # 安装/配置脚本（按模块拆分）
audit/               # 审计相关脚本与规则
```

## ⚙️ 自定义

### profiles（预设组合）

`mfds install` 内置两套 profile（也可自定义模块）：

- `frontend-min`：精简安装（默认模块集合，适合“先跑起来”）
- `frontend-full`：全量安装（包含更多网络/容器/效率工具等）

profile 本质上就是一组模块 ID 的组合，定义在入口脚本 `/bin/mfds` 中（`profile_min` / `profile_full`）。

### modules（模块）

- 模块对应的 Brewfile 在：`/modules/brewfiles/*.Brewfile`
- 模块对应的配置脚本在：`/modules/scripts/*.sh`

你可以按团队习惯在 `modules/brewfiles/` 中增删包，或在 `modules/scripts/` 中增加初始化脚本，并在 `/bin/mfds` 里编排执行顺序。

## 📄 许可证

该项目采用 MIT 许可证 - 详情请参阅 [LICENSE](LICENSE) 文件。
