# macos-frontend-dev-setup Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 将现有仓库重构为 `macos-frontend-dev-setup`，提供 `bin/mfds` 入口，支持前端工作流向的模块化安装（全量/自定义/渐进式）与审计导出（Brewfile + report.md + report.json），并移除旧的 `init.sh` 与 `macdevkit-cli`。

**Architecture:** Bash 为轻量核心（菜单/状态/日志/执行），模块以 Brewfile 为主；审计脚本只读扫描并输出结构化报告。Node 版本管理器采用“fnm 默认 + nvm 可选”。

**Tech Stack:** Bash、Homebrew/Brewfile、macOS 内置工具（defaults、system_profiler 可选）、ShellCheck（质量门禁）

---

## 0) 现状与目标目录结构（锁定）

当前仓库根目录包含：`init.sh`、`macdevkit-cli/`、`README.md` 等。

目标结构（最终状态）：

```text
macos-frontend-dev-setup/
  bin/
    mfds
  modules/
    modules.json
    brewfiles/
      base.Brewfile
      terminal.Brewfile
      ide.Brewfile
      frontend-runtime.Brewfile
      debugging.Brewfile
      network-tools.Brewfile
      containers.Brewfile
      productivity.Brewfile
    scripts/
      node_fnm.sh
      node_nvm.sh
      pnpm.sh
  audit/
    audit.sh
    categories.json
  docs/
    brand.webp
    superpowers/
      specs/
      plans/
  README.md
  README.en.md
  LICENSE
  .gitignore
```

> 备注：`modules.json` 作为未来 UI/自动化接口；但 **mfds 不依赖 jq 才能启动**（启动阶段不解析 JSON；菜单模块列表先在脚本内定义，后续可再做“JSON 驱动菜单”增强）。

---

## Task 1: 仓库改名与目录重排（移除旧入口）

**Files:**
- Create: `bin/.keep`（可选，用于确保目录存在）
- Create: `bin/mfds`（后续任务填充）
- Create: `modules/`, `modules/brewfiles/`, `modules/scripts/`, `audit/`
- Modify: `README.md`, `README.en.md`, `.gitignore`
- Delete: `init.sh`, `macdevkit-cli/`（整个目录）

- [ ] **Step 1: 创建新目录骨架**

Run:
```bash
mkdir -p bin modules/brewfiles modules/scripts audit
```

- [ ] **Step 2: 将旧 README 中的 “MacDevKit” 全面替换为新项目名**

要求：
- 标题、介绍、安装命令全部改为 `macos-frontend-dev-setup`
- 使用方式改为 `./bin/mfds install`、`./bin/mfds audit`
- 删除或标注已移除的 `init.sh` 用法

- [ ] **Step 3: 更新 .gitignore**

追加（示例）：
```gitignore
# mfds runtime
audit-output/
.mfds/
```

- [ ] **Step 4: 删除旧入口与旧 CLI**

Run:
```bash
git rm -f init.sh
git rm -r macdevkit-cli
```

- [ ] **Step 5: 提交**

Run:
```bash
git add README.md README.en.md .gitignore bin modules audit
git commit -m "chore: restructure repo for mfds"
```

---

## Task 2: 新主入口 `bin/mfds`（命令框架 + 状态/日志）

**Files:**
- Create: `bin/mfds`
- Create: `.mfds/.gitkeep`（不提交运行时目录；此文件不需要创建）

- [ ] **Step 1: 创建 `bin/mfds` 基础骨架（可运行、可显示 help）**

`bin/mfds`（完整可运行版本，后续任务再扩展 install/audit 逻辑）：

```bash
#!/usr/bin/env bash
set -euo pipefail

# ==========
# mfds：macos-frontend-dev-setup 主入口
# ==========

MFDS_VERSION="0.1.0"
MFDS_HOME="${HOME}/.mfds"
MFDS_LOG_DIR="${MFDS_HOME}/logs"
MFDS_STATE_FILE="${MFDS_HOME}/state.json"

mkdir -p "${MFDS_LOG_DIR}"

log() {
  # 中文日志，便于用户理解
  local level="$1"; shift
  printf '[%s] %s\n' "${level}" "$*" | tee -a "${MFDS_CURRENT_LOG:-/dev/null}" >/dev/null || true
}

die() {
  log "ERROR" "$*"
  exit 1
}

ensure_cmd() {
  command -v "$1" >/dev/null 2>&1
}

usage() {
  cat <<EOF
mfds ${MFDS_VERSION}

用法：
  mfds install        交互式安装（全量/自定义/渐进式）
  mfds audit          只读盘点当前系统并导出报告
  mfds doctor         检查基础依赖（xcode/brew 等）
  mfds help           显示帮助
EOF
}

cmd_help() { usage; }

cmd_doctor() {
  echo "mfds doctor"
  if ensure_cmd xcode-select; then
    echo "✓ xcode-select 存在"
  else
    echo "✗ xcode-select 不存在（不太正常）"
  fi

  if ensure_cmd brew; then
    echo "✓ Homebrew 已安装：$(command -v brew)"
  else
    echo "✗ Homebrew 未安装"
  fi
}

cmd_install() {
  die "install 尚未实现：请按计划继续完成 Task 4"
}

cmd_audit() {
  local repo_root
  repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
  if [[ ! -f "${repo_root}/audit/audit.sh" ]]; then
    die "未找到 audit/audit.sh"
  fi
  bash "${repo_root}/audit/audit.sh"
}

main() {
  local cmd="${1:-help}"
  shift || true

  # 每次运行生成独立日志文件
  MFDS_CURRENT_LOG="${MFDS_LOG_DIR}/$(date +%Y%m%d-%H%M%S).log"
  touch "${MFDS_CURRENT_LOG}"

  case "${cmd}" in
    help|-h|--help) cmd_help "$@" ;;
    doctor) cmd_doctor "$@" ;;
    install) cmd_install "$@" ;;
    audit) cmd_audit "$@" ;;
    *) usage; die "未知命令：${cmd}" ;;
  esac
}

main "$@"
```

- [ ] **Step 2: 赋予可执行权限并做一次冒烟测试**

Run:
```bash
chmod +x bin/mfds
./bin/mfds help
./bin/mfds doctor
```

Expected:
- 能打印帮助与 doctor 检查信息

- [ ] **Step 3: 提交**

Run:
```bash
git add bin/mfds
git commit -m "feat: add mfds command skeleton"
```

---

## Task 3: 模块清单与 Brewfiles（前端工作流默认集）

**Files:**
- Create: `modules/modules.json`
- Create: `modules/brewfiles/*.Brewfile`

- [ ] **Step 1: 创建 `modules/modules.json`（给未来 UI/自动化使用）**

`modules/modules.json`（示例；可按需增删，但字段要稳定）：

```json
{
  "version": 1,
  "profiles": {
    "frontend-min": ["base", "terminal", "ide", "frontend-runtime", "debugging"],
    "frontend-full": ["base", "terminal", "ide", "frontend-runtime", "debugging", "network-tools", "containers", "productivity"]
  },
  "modules": [
    {
      "id": "base",
      "title": "基础与系统依赖",
      "category": "基础",
      "brewfile": "modules/brewfiles/base.Brewfile",
      "default": true
    },
    {
      "id": "terminal",
      "title": "终端与 Shell 体验",
      "category": "终端",
      "brewfile": "modules/brewfiles/terminal.Brewfile",
      "default": true
    },
    {
      "id": "ide",
      "title": "IDE / 编辑器 / AI 工具",
      "category": "IDE",
      "brewfile": "modules/brewfiles/ide.Brewfile",
      "default": true
    },
    {
      "id": "frontend-runtime",
      "title": "Node.js 与包管理",
      "category": "前端核心",
      "brewfile": "modules/brewfiles/frontend-runtime.Brewfile",
      "default": true
    },
    {
      "id": "debugging",
      "title": "浏览器与调试",
      "category": "调试",
      "brewfile": "modules/brewfiles/debugging.Brewfile",
      "default": true
    },
    {
      "id": "network-tools",
      "title": "API / 抓包 / 网络调试",
      "category": "网络",
      "brewfile": "modules/brewfiles/network-tools.Brewfile",
      "default": false
    },
    {
      "id": "containers",
      "title": "容器与本地服务",
      "category": "容器",
      "brewfile": "modules/brewfiles/containers.Brewfile",
      "default": false
    },
    {
      "id": "productivity",
      "title": "效率工具",
      "category": "效率",
      "brewfile": "modules/brewfiles/productivity.Brewfile",
      "default": false
    }
  ]
}
```

- [ ] **Step 2: 写入各模块 Brewfile（初始集合）**

`modules/brewfiles/base.Brewfile`：
```ruby
tap "homebrew/bundle"

brew "git"
brew "jq"
brew "gh"
brew "shellcheck"
brew "ripgrep"
brew "fd"
brew "bat"
brew "fzf"
brew "tree"
brew "wget"
brew "coreutils"
```

`modules/brewfiles/terminal.Brewfile`：
```ruby
cask "iterm2"
```

`modules/brewfiles/ide.Brewfile`：
```ruby
cask "visual-studio-code"
cask "cursor"
# Codex/Trae/Claude Code：若存在可靠 cask，再加入；否则走 manual 指引（后续任务补）
```

`modules/brewfiles/frontend-runtime.Brewfile`：
```ruby
brew "fnm"
brew "nvm" # 可选：安装不代表启用，mfds install 会提供选择
```

`modules/brewfiles/debugging.Brewfile`：
```ruby
cask "google-chrome"
cask "firefox"
```

`modules/brewfiles/network-tools.Brewfile`：
```ruby
cask "apifox"
cask "postman"
# 抓包：二选一或可选；先提供一项作为起点
cask "charles"
```

`modules/brewfiles/containers.Brewfile`：
```ruby
cask "docker"
```

`modules/brewfiles/productivity.Brewfile`：
```ruby
cask "rectangle"
cask "alfred"
```

- [ ] **Step 3: 提交**

Run:
```bash
git add modules/modules.json modules/brewfiles
git commit -m "feat: add module metadata and brewfiles"
```

---

## Task 4: `mfds install`（交互式：全量/自定义/渐进式 + Node 方案选择 + pnpm）

**Files:**
- Modify: `bin/mfds`
- Create: `modules/scripts/node_fnm.sh`
- Create: `modules/scripts/node_nvm.sh`
- Create: `modules/scripts/pnpm.sh`

### 4.1 安装流程关键点（实现约束）

1. **Bootstrap 不依赖 jq**：在新机最早期阶段，可能还没装 jq。`mfds install` 必须能先完成 Xcode CLT + brew 安装。
2. **brew bundle 作为主要安装器**：模块安装用 `brew bundle --file <Brewfile>`
3. **渐进式**：每个模块执行后写 `~/.mfds/state.json`（完成/失败）
4. **Node 管理器可选**：fnm 默认，nvm 可选（安装和启用分开）
5. **pnpm**：默认启用；建议走 corepack（Node>=16.10）

- [ ] **Step 1: 在 `bin/mfds` 中实现 install 菜单（先硬编码模块列表）**

在 `bin/mfds` 增加（示例实现，直接粘贴到文件中并替换 `cmd_install`）：

```bash
cmd_install() {
  local repo_root
  repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

  echo "mfds install"
  echo "1) 全量安装（frontend-full）"
  echo "2) 最小安装（frontend-min）"
  echo "3) 自定义安装（按模块选择）"
  echo "4) 渐进式继续（读取 state.json）"
  echo "请选择："
  read -r mode

  case "${mode}" in
    1) mfds_install_profile "frontend-full" "${repo_root}" ;;
    2) mfds_install_profile "frontend-min" "${repo_root}" ;;
    3) mfds_install_custom "${repo_root}" ;;
    4) mfds_install_resume "${repo_root}" ;;
    *) die "无效选项：${mode}" ;;
  esac
}
```

并在同文件追加辅助函数（最小可跑版本）：

```bash
mfds_install_profile() {
  local profile="$1"
  local repo_root="$2"

  # 这里先硬编码，后续如需再升级为读取 modules.json
  local modules=()
  if [[ "${profile}" == "frontend-min" ]]; then
    modules=(base terminal ide frontend-runtime debugging)
  else
    modules=(base terminal ide frontend-runtime debugging network-tools containers productivity)
  fi

  mfds_bootstrap "${repo_root}"
  mfds_install_modules "${repo_root}" "${modules[@]}"
}

mfds_install_custom() {
  local repo_root="$1"
  mfds_bootstrap "${repo_root}"

  local all=(base terminal ide frontend-runtime debugging network-tools containers productivity)
  local selected=()

  echo "可选模块："
  local i=1
  for m in "${all[@]}"; do
    echo "${i}) ${m}"
    i=$((i+1))
  done
  echo "输入要安装的编号（用空格分隔，例如：1 2 4），然后回车："
  read -r line
  for idx in ${line}; do
    selected+=("${all[$((idx-1))]}")
  done

  mfds_install_modules "${repo_root}" "${selected[@]}"
}

mfds_install_resume() {
  local repo_root="$1"
  mfds_bootstrap "${repo_root}"

  if [[ ! -f "${MFDS_STATE_FILE}" ]]; then
    die "未找到状态文件：${MFDS_STATE_FILE}"
  fi
  echo "暂定：resume 第一版不做 JSON 解析（避免依赖 jq）。"
  echo "请先用 profile 或自定义安装。后续再增强 resume 逻辑。"
}
```

- [ ] **Step 2: 实现 bootstrap（Xcode CLT + Homebrew）**

在 `bin/mfds` 追加：

```bash
mfds_bootstrap() {
  local repo_root="$1"
  (void)repo_root

  # 1) Xcode CLT
  if xcode-select -p >/dev/null 2>&1; then
    log "INFO" "Xcode Command Line Tools 已安装"
  else
    log "INFO" "开始安装 Xcode Command Line Tools（会弹系统窗口）"
    xcode-select --install || true
    echo "请等待 Xcode CLT 安装完成后按回车继续..."
    read -r
  fi

  # 2) Homebrew
  if ensure_cmd brew; then
    log "INFO" "Homebrew 已安装"
  else
    log "INFO" "开始安装 Homebrew（官方安装脚本）"
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

    # 将 brew 注入当前 shell（适配 Intel/Apple Silicon）
    if [[ -x /opt/homebrew/bin/brew ]]; then
      eval "$(/opt/homebrew/bin/brew shellenv)"
    elif [[ -x /usr/local/bin/brew ]]; then
      eval "$(/usr/local/bin/brew shellenv)"
    fi
  fi

  brew update || true
}
```

> 注意：这里用了 curl。若用户网络受限，可后续在 README 增加代理/镜像说明，但实现不要引入过重逻辑。

- [ ] **Step 3: 实现模块安装（brew bundle） + 失败处理**

在 `bin/mfds` 追加：

```bash
mfds_install_modules() {
  local repo_root="$1"; shift
  local modules=("$@")

  for m in "${modules[@]}"; do
    local brewfile="${repo_root}/modules/brewfiles/${m}.Brewfile"
    if [[ ! -f "${brewfile}" ]]; then
      log "ERROR" "未找到 Brewfile：${brewfile}"
      continue
    fi

    log "INFO" "开始安装模块：${m}"
    if brew bundle --file "${brewfile}"; then
      log "INFO" "模块安装成功：${m}"
      mfds_state_mark_done "${m}"
    else
      log "ERROR" "模块安装失败：${m}"
      mfds_state_mark_failed "${m}"
    fi

    # Node 模块执行“启用脚本”（fnm/nvm 二选一 + pnpm）
    if [[ "${m}" == "frontend-runtime" ]]; then
      mfds_setup_node_and_pnpm "${repo_root}"
    fi
  done
}
```

再补充最小 state 写入（不依赖 jq，手工写 JSON；仅满足 resume 的未来增强）：

```bash
mfds_state_init_if_needed() {
  mkdir -p "${MFDS_HOME}"
  if [[ ! -f "${MFDS_STATE_FILE}" ]]; then
    cat > "${MFDS_STATE_FILE}" <<EOF
{"version":1,"done":[],"failed":[]}
EOF
  fi
}

mfds_state_mark_done() {
  local mod="$1"
  mfds_state_init_if_needed
  # 轻量写入：追加到 done 数组（不做去重，后续再优化）
  local escaped="${mod//\"/\\\"}"
  perl -0777 -i -pe 's/"done":\[(.*?)\]/"done":[\1'"${escaped:+\"\Q$escaped\E\"}"',]/s' "${MFDS_STATE_FILE}" || true
}

mfds_state_mark_failed() {
  local mod="$1"
  mfds_state_init_if_needed
  local escaped="${mod//\"/\\\"}"
  perl -0777 -i -pe 's/"failed":\[(.*?)\]/"failed":[\1'"${escaped:+\"\Q$escaped\E\"}"',]/s' "${MFDS_STATE_FILE}" || true
}
```

> 说明：这里用 perl 是因为 macOS 通常自带 perl（且比 bash 纯手搓 JSON 更稳）。后续如确认 brew 已安装 jq，可再把 state 更新迁移为 `jq` 方案，并修复“尾逗号/去重”等细节。

- [ ] **Step 4: Node 版本管理器选择（fnm 默认 + nvm 可选）**

创建 `modules/scripts/node_fnm.sh`：

```bash
#!/usr/bin/env bash
set -euo pipefail

# 使用 fnm 初始化 zsh（尽量不重）
ZSHRC="${HOME}/.zshrc"
LINE='eval "$(fnm env --use-on-cd --shell zsh)"'

grep -F "${LINE}" "${ZSHRC}" >/dev/null 2>&1 || {
  printf '\n# mfds: fnm 初始化\n%s\n' "${LINE}" >> "${ZSHRC}"
}

if command -v fnm >/dev/null 2>&1; then
  fnm install --lts
  fnm default lts-latest
fi
```

创建 `modules/scripts/node_nvm.sh`：

```bash
#!/usr/bin/env bash
set -euo pipefail

ZSHRC="${HOME}/.zshrc"
NVM_DIR_LINE='export NVM_DIR="$HOME/.nvm"'
NVM_SH_LINE='[ -s "$(brew --prefix nvm)/nvm.sh" ] && \. "$(brew --prefix nvm)/nvm.sh"'

mkdir -p "${HOME}/.nvm"
grep -F "${NVM_DIR_LINE}" "${ZSHRC}" >/dev/null 2>&1 || printf '\n# mfds: nvm 初始化\n%s\n' "${NVM_DIR_LINE}" >> "${ZSHRC}"
grep -F "${NVM_SH_LINE}" "${ZSHRC}" >/dev/null 2>&1 || printf '%s\n' "${NVM_SH_LINE}" >> "${ZSHRC}"

export NVM_DIR="${HOME}/.nvm"
# shellcheck disable=SC1090
source "$(brew --prefix nvm)/nvm.sh"

nvm install --lts
nvm alias default node
```

创建 `modules/scripts/pnpm.sh`：

```bash
#!/usr/bin/env bash
set -euo pipefail

if ! command -v node >/dev/null 2>&1; then
  echo "未检测到 node，跳过 pnpm 启用"
  exit 0
fi

if command -v corepack >/dev/null 2>&1; then
  corepack enable
  corepack prepare pnpm@latest --activate
else
  # 兜底：若 corepack 不存在，再用 npm 安装（不是首选，但保证可用）
  npm i -g pnpm
fi
```

在 `bin/mfds` 追加选择与执行：

```bash
mfds_setup_node_and_pnpm() {
  local repo_root="$1"
  echo "选择 Node 版本管理器："
  echo "1) fnm（默认）"
  echo "2) nvm"
  read -r node_choice

  case "${node_choice}" in
    2) bash "${repo_root}/modules/scripts/node_nvm.sh" ;;
    *) bash "${repo_root}/modules/scripts/node_fnm.sh" ;;
  esac

  bash "${repo_root}/modules/scripts/pnpm.sh"
}
```

- [ ] **Step 5: ShellCheck 检查**

Run:
```bash
shellcheck bin/mfds audit/audit.sh modules/scripts/*.sh
```

- [ ] **Step 6: 提交**

Run:
```bash
git add bin/mfds modules/scripts
git commit -m "feat: interactive install with brew bundle and node setup"
```

---

## Task 5: 审计脚本 `audit/audit.sh`（导出 Brewfile + report.md + report.json）

**Files:**
- Create: `audit/audit.sh`
- Create: `audit/categories.json`

- [ ] **Step 1: 创建 `audit/categories.json`（初始映射，后续可扩展）**

示例：
```json
{
  "categories": [
    {"id":"base","title":"基础与系统依赖"},
    {"id":"terminal","title":"终端与 Shell"},
    {"id":"ide","title":"IDE / 编辑器 / AI"},
    {"id":"frontend-runtime","title":"前端运行时"},
    {"id":"debugging","title":"浏览器与调试"},
    {"id":"network-tools","title":"API / 抓包 / 网络"},
    {"id":"containers","title":"容器"},
    {"id":"productivity","title":"效率工具"},
    {"id":"uncategorized","title":"未分类"}
  ],
  "rules": {
    "visual-studio-code": "ide",
    "cursor": "ide",
    "google-chrome": "debugging",
    "firefox": "debugging",
    "fnm": "frontend-runtime",
    "nvm": "frontend-runtime",
    "docker": "containers",
    "apifox": "network-tools",
    "postman": "network-tools",
    "charles": "network-tools",
    "rectangle": "productivity",
    "alfred": "productivity",
    "iterm2": "terminal",
    "git": "base",
    "jq": "base",
    "gh": "base"
  }
}
```

- [ ] **Step 2: 实现 `audit/audit.sh`（只读）**

`audit/audit.sh`（第一版可接受实现；后续再迭代增强）：

```bash
#!/usr/bin/env bash
set -euo pipefail

# ==========
# mfds audit：只读盘点与导出
# ==========

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT_ROOT="${REPO_ROOT}/audit-output"
TS="$(date +%Y%m%d-%H%M%S)"
OUT_DIR="${OUT_ROOT}/${TS}"

mkdir -p "${OUT_DIR}"

note() { printf '%s\n' "$*" | tee -a "${OUT_DIR}/notes.md" >/dev/null; }

json_escape() {
  # 简单 JSON 转义：\ " 换行
  sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' -e ':a;N;$!ba;s/\n/\\n/g'
}

note "# mfds audit"
note "- 时间：${TS}"

# 1) Brewfile（若存在 brew）
if command -v brew >/dev/null 2>&1; then
  note "- Homebrew：$(command -v brew)"
  (cd "${OUT_DIR}" && brew bundle dump --force) || note "- Brewfile 导出失败"
  brew list --formula > "${OUT_DIR}/brew-formulae.txt" || true
  brew list --cask > "${OUT_DIR}/brew-casks.txt" || true
else
  note "- 未检测到 Homebrew，跳过 Brewfile 导出"
fi

# 2) MAS（若有 mas）
if command -v mas >/dev/null 2>&1; then
  mas list > "${OUT_DIR}/mas-list.txt" || true
else
  note "- 未检测到 mas，跳过 App Store 清单导出"
fi

# 3) /Applications 扫描
if [[ -d "/Applications" ]]; then
  ls -1 "/Applications" > "${OUT_DIR}/applications.txt" || true
fi

# 4) VS Code 扩展
if command -v code >/dev/null 2>&1; then
  code --list-extensions > "${OUT_DIR}/vscode-extensions.txt" || true
else
  note "- 未检测到 code 命令，跳过 VS Code 扩展导出"
fi

# 5) Node / fnm / pnpm 信息
{
  echo "node: $(command -v node 2>/dev/null || echo N/A)"
  echo "node_version: $(node -v 2>/dev/null || echo N/A)"
  echo "fnm: $(command -v fnm 2>/dev/null || echo N/A)"
  echo "fnm_version: $(fnm --version 2>/dev/null || echo N/A)"
  echo "nvm: $(command -v nvm 2>/dev/null || echo N/A)"
  echo "pnpm: $(command -v pnpm 2>/dev/null || echo N/A)"
  echo "pnpm_version: $(pnpm -v 2>/dev/null || echo N/A)"
} > "${OUT_DIR}/node.txt"

if command -v pnpm >/dev/null 2>&1; then
  pnpm -g list --depth 0 > "${OUT_DIR}/pnpm-globals.txt" || true
fi

# 6) 生成 report.json（不依赖 jq）
# 说明：第一版只做关键文件引用与少量字段，后续可再增强为“分类后的 items 列表”
{
  printf '{'
  printf '"generatedAt":"%s",' "${TS}"
  printf '"outputDir":"%s",' "$(printf '%s' "${OUT_DIR}" | json_escape)"
  printf '"files":{'
  printf '"Brewfile":%s,' "$( [[ -f "${OUT_DIR}/Brewfile" ]] && printf '"Brewfile"' || printf 'null')"
  printf '"reportMd":"report.md",'
  printf '"applicationsTxt":%s,' "$( [[ -f "${OUT_DIR}/applications.txt" ]] && printf '"applications.txt"' || printf 'null')"
  printf '"brewFormulaeTxt":%s,' "$( [[ -f "${OUT_DIR}/brew-formulae.txt" ]] && printf '"brew-formulae.txt"' || printf 'null')"
  printf '"brewCasksTxt":%s,' "$( [[ -f "${OUT_DIR}/brew-casks.txt" ]] && printf '"brew-casks.txt"' || printf 'null')"
  printf '"vscodeExtensionsTxt":%s' "$( [[ -f "${OUT_DIR}/vscode-extensions.txt" ]] && printf '"vscode-extensions.txt"' || printf 'null')"
  printf '}'
  printf '}'
} > "${OUT_DIR}/report.json"

# 7) 生成 report.md（可读汇总）
{
  echo "# mfds audit report"
  echo
  echo "- 生成时间：${TS}"
  echo "- 输出目录：${OUT_DIR}"
  echo
  echo "## 主要导出文件"
  echo
  ls -1 "${OUT_DIR}" | sed 's/^/- /'
  echo
  echo "## 说明"
  echo
  echo "- 本报告为只读盘点，不会安装/卸载任何软件。"
  echo "- 若需要“按前端工作流分类”的更细结果，可在后续迭代中基于 categories.json 加强 report.json 结构。"
} > "${OUT_DIR}/report.md"

echo "✓ audit 完成：${OUT_DIR}"
```

- [ ] **Step 3: 冒烟测试**

Run:
```bash
chmod +x audit/audit.sh
./bin/mfds audit
ls -1 audit-output | tail -n 3
```

- [ ] **Step 4: 提交**

Run:
```bash
git add audit/audit.sh audit/categories.json
git commit -m "feat: add audit exporter"
```

---

## Task 6: 文档完善 + 质量门禁（ShellCheck）

**Files:**
- Modify: `README.md`, `README.en.md`
- (Optional) Create: `Makefile`（提供 lint 命令）

- [ ] **Step 1: README 增加推荐工作流**

要求（中文 README 至少包含）：
- 安装（clone 后直接运行）
- `./bin/mfds doctor`
- “旧电脑先 audit → 新电脑按模块 install”的流程说明
- Node 管理器说明：fnm 默认、nvm 可选

- [ ] **Step 2: 增加 lint 命令（可选）**

`Makefile` 示例：
```makefile
.PHONY: lint
lint:
\tshellcheck bin/mfds audit/audit.sh modules/scripts/*.sh
```

- [ ] **Step 3: 本地检查**

Run:
```bash
make lint || shellcheck bin/mfds audit/audit.sh modules/scripts/*.sh
```

- [ ] **Step 4: 提交**

Run:
```bash
git add README.md README.en.md Makefile
git commit -m "docs: update usage for mfds"
```

---

## Plan Self-Review（自检清单）

1. **Spec 覆盖**：
   - 项目名/目录结构 ✅（Task 1/0）
   - 入口 `mfds` ✅（Task 2）
   - 模块化 Brewfile ✅（Task 3/4）
   - 交互式安装 ✅（Task 4）
   - fnm 默认 + nvm 可选 ✅（Task 4）
   - audit 三件套 ✅（Task 5；report.json 第一版为轻量结构，后续可增强分类细节）
   - 移除旧 CLI ✅（Task 1）
2. **占位符扫描**：无 “TODO/TBD”；如需增强 resume/分类细节，明确写为“后续迭代”而非本次必做。
3. **一致性**：命令统一为 `./bin/mfds`，运行时目录统一为 `~/.mfds`。

---

## Execution Handoff

计划已完成并保存到 `docs/superpowers/plans/2026-04-26-macos-frontend-dev-setup.md`。

两种执行方式你选一个：
1) **Subagent-Driven（推荐）**：我按 Task 逐个派子代理实现，每个 Task 结束你确认再继续  
2) **Inline Execution**：我在当前会话按 Task 直接执行重构与实现（中间关键点会停下来让你确认）

你想用哪一种？

