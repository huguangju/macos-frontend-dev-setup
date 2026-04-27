# mfds export-config + apply-config Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 在旧机器上用 `mfds export-config` 导出一份单文件 JSON 配置（尽可能完整），在新机器上用 `mfds apply-config --file <json>` 自动复刻可复现的软件与配置，并产出不可复现项的手动清单；同时支持 `--dry-run` 预演。

**Architecture:** `bin/mfds` 新增两个子命令。导出端生成“稳定格式的 JSON”（数组逐行输出）以便在不引入 jq/python 作为硬依赖的情况下，在导入端用 awk/sed 解析固定 schema。导入端不使用 `brew bundle`，改用 `brew tap / brew install / brew install --cask` 的幂等安装，避免 bundle 参数兼容问题与 lock 文件困扰。VS Code 扩展复用 `modules/scripts/vscode_extensions.sh`，通过 mktemp 生成临时列表文件。

**Tech Stack:** Bash（macOS bash 3.2 兼容）、Homebrew、awk/sed、mktemp

---

## File Structure / Touch Points

**Modify**
- `bin/mfds`：新增 `export-config` / `apply-config` 命令、参数解析、JSON 生成/解析、安装执行、dry-run、手动清单输出。
- `README.md`：增加导出/导入配置的使用说明、提醒用户手动备份配置（引用 spec 的 checklist）。
- `README.en.md`：同步英文说明。

**Create**
- （可选）`docs/examples/mfds-config.example.json`：一个示例配置文件（非必须，但有助用户理解）。

---

## Task 1: 新增命令骨架与 usage/help 文档

**Files:**
- Modify: `bin/mfds`
- Modify: `README.md`
- Modify: `README.en.md`

- [ ] **Step 1: 在 `usage()` 增加命令说明**

在 `bin/mfds` 的 `usage()` 中追加两行：
```bash
  mfds export-config  导出单文件迁移配置（JSON）
  mfds apply-config   导入配置并复刻环境（支持 --dry-run）
```

- [ ] **Step 2: 在 `main()` 增加分发**

在 `main()` case 中加入：
```bash
export-config) cmd_export_config "$@" ;;
apply-config) cmd_apply_config "$@" ;;
```

- [ ] **Step 3: README 增加最小用法（先占位）**

中文 README：
```bash
./bin/mfds export-config --out mfds-config.json
./bin/mfds apply-config --file mfds-config.json --dry-run
./bin/mfds apply-config --file mfds-config.json
```

英文 README 同步。

- [ ] **Step 4: Commit**

Run:
```bash
git add bin/mfds README.md README.en.md
git commit -m "feat: add export-config/apply-config command skeleton"
```

---

## Task 2: 实现 `mfds export-config`（生成稳定 JSON 单文件）

**Files:**
- Modify: `bin/mfds`
- (Optional) Create: `docs/examples/mfds-config.example.json`

### 约束
- 输出必须是严格 JSON
- 输出格式要“可解析”：数组尽量一行一个元素（避免复杂 JSON 解析器）
- 不导出敏感内容（只导清单）

- [ ] **Step 1: 参数解析**

支持：
- `--out <path>`（默认：`mfds-config-<hostname>-<timestamp>.json`）
- `--include-applications true|false`（默认 true）

示例解析代码（放入 `cmd_export_config` 开头）：
```bash
cmd_export_config() {
  local out=""
  local include_apps="true"
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --out) out="$2"; shift 2 ;;
      --include-applications) include_apps="$2"; shift 2 ;;
      *) die "未知参数：$1" ;;
    esac
  done
  local ts host root
  ts="$(date +%Y%m%d-%H%M%S)"
  host="$(hostname -s 2>/dev/null || hostname)"
  root="$(repo_root)"
  [[ -z "${out}" ]] && out="${root}/mfds-config-${host}-${ts}.json"
  ...
}
```

- [ ] **Step 2: 采集数据**

采集函数（可内联在 cmd 内）：
```bash
have_brew="false"
ensure_cmd brew && have_brew="true"

brew_taps=""; brew_formulae=""; brew_casks=""
if [[ "${have_brew}" == "true" ]]; then
  brew_taps="$(brew tap 2>/dev/null || true)"
  brew_formulae="$(brew list --formula 2>/dev/null || true)"
  brew_casks="$(brew list --cask 2>/dev/null || true)"
fi

vscode_exts=""
if ensure_cmd code; then
  vscode_exts="$(code --list-extensions 2>/dev/null || true)"
fi

node_pref="fnm"
if [[ -s "${HOME}/.nvm/nvm.sh" ]]; then node_pref="nvm"; fi

apps_list=""
if [[ "${include_apps}" == "true" ]] && is_darwin; then
  apps_list="$(ls -1 /Applications 2>/dev/null || true)"
fi
```

- [ ] **Step 3: 将 VS Code 扩展拆成 recommended/optional**

规则：将 AI 扩展归为 optional（可扩展列表）：
```bash
is_ai_extension() {
  case "$1" in
    github.copilot-chat|github.copilot|anthropic.claude-code) return 0 ;;
    *) return 1 ;;
  esac
}
```

遍历 `vscode_exts`，分别拼接两个列表字符串（每行一个 id）。

- [ ] **Step 4: 输出稳定 JSON（关键）**

实现一个“输出 JSON array”函数：输入为多行列表，输出为：
```json
[
  "a",
  "b"
]
```

代码：
```bash
json_escape() { printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'; }

json_array_multiline() {
  # 从 stdin 读多行，过滤空行，输出 JSON array（每项一行，便于 apply-config 解析）
  local first="true"
  printf '[\n'
  local line
  while IFS= read -r line; do
    [[ -z "${line}" ]] && continue
    line="$(json_escape "${line}")"
    if [[ "${first}" == "true" ]]; then
      first="false"
      printf '  "%s"' "${line}"
    else
      printf ',\n  "%s"' "${line}"
    fi
  done
  if [[ "${first}" == "true" ]]; then
    printf ']'
  else
    printf '\n]'
  fi
}
```

最后拼整个 JSON 到 `${out}`：
```bash
{
  printf '{\n'
  printf '  "schema_version": 1,\n'
  printf '  "meta": {\n'
  printf '    "generated_at": "%s",\n' "$(date -u +%FT%TZ)"
  printf '    "hostname": "%s",\n' "$(json_escape "${host}")"
  printf '    "os": "%s",\n' "$(json_escape "$(uname -a 2>/dev/null || true)")"
  printf '    "mfds_version": "%s"\n' "${MFDS_VERSION}"
  printf '  },\n'

  printf '  "brew": {\n'
  printf '    "taps": '; printf '%s' "${brew_taps}" | json_array_multiline; printf ',\n'
  printf '    "formulae": '; printf '%s' "${brew_formulae}" | json_array_multiline; printf ',\n'
  printf '    "casks": '; printf '%s' "${brew_casks}" | json_array_multiline; printf '\n'
  printf '  },\n'

  printf '  "node": {\n'
  printf '    "preferred_manager": "%s",\n' "${node_pref}"
  printf '    "allow_nvm": true,\n'
  printf '    "pnpm": { "enable_corepack": true }\n'
  printf '  },\n'

  printf '  "vscode": {\n'
  printf '    "extensions": {\n'
  printf '      "recommended": '; printf '%s' "${vscode_reco}" | json_array_multiline; printf ',\n'
  printf '      "optional": '; printf '%s' "${vscode_opt}" | json_array_multiline; printf '\n'
  printf '    }\n'
  printf '  },\n'

  printf '  "applications": {\n'
  printf '    "enabled": %s,\n' "$([[ "${include_apps}" == "true" ]] && echo "true" || echo "false")"
  printf '    "items": '; printf '%s' "${apps_list}" | json_array_multiline; printf '\n'
  printf '  }\n'
  printf '}\n'
} > "${out}"
```

- [ ] **Step 5: 冒烟测试（旧机）**

Run:
```bash
./bin/mfds export-config --out /tmp/mfds-config.json
python -m json.tool /tmp/mfds-config.json >/dev/null 2>&1 || cat /tmp/mfds-config.json | head
```

Expected:
- JSON 合法
- brew/扩展/apps 三类数组均存在（允许为空数组）

- [ ] **Step 6: Commit**

Run:
```bash
git add bin/mfds docs/examples/mfds-config.example.json
git commit -m "feat: export-config generates single JSON config"
```

---

## Task 3: 实现 `mfds apply-config --file <json>`（解析 + 幂等安装 + manual 清单）

**Files:**
- Modify: `bin/mfds`
- Modify: `README.md`, `README.en.md`

### 关键约束
- 不引入 jq/python 作为硬依赖
- 支持 `--dry-run`（不安装、不写 zshrc、不写 state）
- 支持跳过项：`--skip-vscode-extensions`、`--skip-node`、`--skip-casks`、`--skip-formulae`

- [ ] **Step 1: 参数解析**

`cmd_apply_config` 支持：
```bash
cmd_apply_config() {
  local file=""
  local dry_run="false"
  local skip_vscode="false"
  local skip_node="false"
  local skip_casks="false"
  local skip_formulae="false"
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --file) file="$2"; shift 2 ;;
      --dry-run) dry_run="true"; shift ;;
      --skip-vscode-extensions) skip_vscode="true"; shift ;;
      --skip-node) skip_node="true"; shift ;;
      --skip-casks) skip_casks="true"; shift ;;
      --skip-formulae) skip_formulae="true"; shift ;;
      *) die "未知参数：$1" ;;
    esac
  done
  [[ -z "${file}" ]] && die "缺少参数：--file <config.json>"
  [[ ! -f "${file}" ]] && die "配置文件不存在：${file}"
  ...
}
```

- [ ] **Step 2: 实现 JSON 解析器（按稳定格式扫描）**

实现一个函数：提取某个 array 字段的 items（每行一个，去掉引号/逗号）。

```bash
json_extract_array_items() {
  # $1: file, $2: key name (e.g. "formulae")
  awk -v key="\"$2\"" '
    BEGIN{in=0}
    $0 ~ key"[[:space:]]*:[[:space:]]*\\[" {in=1; next}
    in==1 && $0 ~ /\\]/ {in=0; exit}
    in==1 {
      gsub(/^[[:space:]]*"/, "", $0)
      gsub(/",[[:space:]]*$/, "", $0)
      gsub(/"[[:space:]]*$/, "", $0)
      if(length($0)>0) print $0
    }
  ' "$1"
}
```

提取 string 字段（preferred_manager）：
```bash
json_extract_string_value() {
  # $1 file, $2 key
  awk -v key="\"$2\"" '
    $0 ~ key"[[:space:]]*:" {
      # "preferred_manager": "fnm",
      sub(/.*:[[:space:]]*"/, "", $0)
      sub(/".*$/, "", $0)
      print $0
      exit
    }
  ' "$1"
}
```

> 注意：我们只需要解析 export-config 生成的稳定格式，不做通用 JSON parser。

- [ ] **Step 3: brew 幂等安装（不使用 brew bundle）**

新增 helpers：
```bash
brew_install_formulae_list() {
  local name
  while IFS= read -r name; do
    [[ -z "${name}" ]] && continue
    if brew list --formula "${name}" >/dev/null 2>&1; then
      log "INFO" "✓ brew ${name} 已安装"
    else
      log "INFO" "→ brew install ${name}"
      brew install "${name}"
    fi
  done
}

brew_install_casks_list() {
  local name
  while IFS= read -r name; do
    [[ -z "${name}" ]] && continue
    if brew list --cask "${name}" >/dev/null 2>&1; then
      log "INFO" "✓ cask ${name} 已安装"
    else
      log "INFO" "→ brew install --cask ${name}"
      brew install --cask "${name}"
    fi
  done
}

brew_tap_list() {
  local tap
  while IFS= read -r tap; do
    [[ -z "${tap}" ]] && continue
    if brew tap | grep -qxF "${tap}"; then
      log "INFO" "✓ tap ${tap} 已存在"
    else
      log "INFO" "→ brew tap ${tap}"
      brew tap "${tap}"
    fi
  done
}
```

在 dry-run 时，仅打印将要执行的命令，不执行。

- [ ] **Step 4: Node/pnpm 与 VS Code 扩展**

Node：
- 读取 `preferred_manager`
- 若 dry-run：仅打印将安装的 manager
- 否则：
  - `ensure_brew_formula fnm|nvm`
  - 调用 `modules/scripts/node_fnm.sh` 或 `node_nvm.sh`
  - 调用 `modules/scripts/pnpm.sh`

VS Code 扩展：
- 从 config 提取 recommended/optional 列表
- 用 `mktemp` 写入临时文件
- 复用 `modules/scripts/vscode_extensions.sh`
- optional 默认提示用户是否安装（或提供 `--include-optional-vscode`，本次先交互）

- [ ] **Step 5: /Applications 参考清单与 manual 输出**

输出 `mfds-manual-<timestamp>.md`（仓库根目录），内容至少包含：
- 本次 apply-config 使用的配置文件路径
- 缺失但不可自动复现的 app 列表（用 /Applications 当前扫描对比 config.applications.items）

对比逻辑：
```bash
apps_missing=""
if is_darwin; then
  current_apps="$(ls -1 /Applications 2>/dev/null || true)"
  while IFS= read -r app; do
    [[ -z "${app}" ]] && continue
    if ! printf '%s\n' "${current_apps}" | grep -qxF "${app}"; then
      apps_missing+="${app}\n"
    fi
  done < <(json_extract_array_items "${file}" "items")
fi
```

> 注意：`items` 在 JSON 里不止一个字段会叫 items；因此应用清单建议改 key 为 `"applications_items"` 或在解析时限定在 `"applications": {` 块内。**实现时请改用更安全的解析：`json_extract_applications_items()`，扫描 `"applications": {` 之后的 `"items": [`。**

- [ ] **Step 6: 与 state.json v2 的集成**

apply-config 执行时：
- 非 dry-run：写入 state v2，记录步骤/模块的 ok/failed（可使用现有 per-module status 写入方法，模块名用 `apply:brew-formulae` 等虚拟 id）
- dry-run：不写 state（只写日志）

- [ ] **Step 7: 冒烟测试（新机/当前机 dry-run）**

Run:
```bash
./bin/mfds export-config --out /tmp/mfds-config.json
./bin/mfds apply-config --file /tmp/mfds-config.json --dry-run
```

Expected:
- 输出“将执行哪些 brew install / cask install / 扩展安装”
- 退出码 0

- [ ] **Step 8: Commit**

Run:
```bash
git add bin/mfds README.md README.en.md
git commit -m "feat: apply-config installs from exported config"
```

---

## Task 4: 文档与用户提醒（备份 checklist + 新机流程）

**Files:**
- Modify: `README.md`, `README.en.md`

- [ ] **Step 1: 在 README 增加迁移主流程**

中文：
```bash
# 旧机
./bin/mfds export-config --out mfds-config.json

# 把 mfds-config.json 复制到新机（U 盘/Airdrop/网盘）

# 新机
./bin/mfds apply-config --file mfds-config.json --dry-run
./bin/mfds apply-config --file mfds-config.json
```

并加一段“手动备份清单”（引用 spec 2.3 的内容，保持简短）。

- [ ] **Step 2: 英文 README 同步**

- [ ] **Step 3: Commit**

Run:
```bash
git add README.md README.en.md
git commit -m "docs: add export/apply config workflow"
```

---

## Plan Self-Review

1) **Spec coverage**
- export-config 单文件 JSON ✅（Task 2）
- apply-config 自动复刻 + manual 清单 ✅（Task 3）
- dry-run ✅（Task 3）
- 不手动对比 audit-output ✅（直接用 config file）

2) **Placeholder scan**
- 避免 “TODO/TBD”，关键点给出具体 awk/sed 解析与 brew 安装命令 ✅

3) **风险**
- JSON 解析依赖“稳定格式”；我们通过 export-config 控制输出，降低风险 ✅

---

## Execution Handoff

计划已保存到 `docs/superpowers/plans/2026-04-27-mfds-export-apply-config.md`。

两种执行方式：
1) **Subagent-Driven（推荐）**
2) **Inline Execution**

你想用哪一种？

