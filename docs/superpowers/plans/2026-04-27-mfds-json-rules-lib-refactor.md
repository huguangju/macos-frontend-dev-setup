# mfds JSON parsing + rules + lib refactor Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 在保持 macOS bash 3.2 兼容的前提下，依次完成 3 个工程化优化：JSON 解析优先 python3、cleaning 规则外置到 rules.json、拆分 bin/mfds 为 lib 结构，并通过 self-test/乾跑确保不回归。

**Architecture:** 先做最小侵入式改造：新增 `lib/json_compat.sh`（或内联函数）为 JSON 读取提供 python3 优先 + awk fallback；然后增加 `modules/cleaning/rules.json` 并让 clean-config 通过统一 JSON API 读取规则；最后将 `bin/mfds` 中的通用函数抽到 `lib/`，入口脚本只保留分发与 source。每一步独立 commit，且每步可用 `mfds self-test` + `export-config/clean-config/apply-config --dry-run` 冒烟。

**Tech Stack:** Bash 3.2、python3（可选）、awk/sed、shellcheck（CI）

---

## File Structure / Touch Points

**Create**
- `lib/json.sh`：JSON 读取统一 API（python3 优先，fallback）
- `modules/cleaning/rules.json`：通用清洗规则（v1）
- （后续拆分）`lib/log.sh`、`lib/brew.sh`、`lib/cleaning.sh`

**Modify**
- `bin/mfds`：替换 config_read_* 的使用为统一 JSON API；支持读取 rules.json；逐步移走通用函数到 lib。
- `README.md` / `README.en.md`：简短说明 rules.json 可配置（可选）。

---

## Task 1: JSON 解析统一 API（python3 优先，fallback awk）

**Files:**
- Create: `lib/json.sh`
- Modify: `bin/mfds`

### 目标
让 `apply-config`、`clean-config` 不再依赖“稳定格式 JSON”，即使用户用格式化工具/手动编辑也能正确解析。

- [ ] **Step 1: 创建 `lib/json.sh`**

在 `lib/json.sh` 中实现以下函数：

```bash
#!/usr/bin/env bash
set -euo pipefail

have_python3() { command -v python3 >/dev/null 2>&1; }

json_get_string_py() {
  local file="$1" path="$2"
  python3 - "$file" "$path" <<'PY'
import json, sys
file, path = sys.argv[1], sys.argv[2]
with open(file, "r", encoding="utf-8") as f:
  data = json.load(f)
cur = data
for k in path.split("."):
  if isinstance(cur, dict) and k in cur:
    cur = cur[k]
  else:
    cur = None
    break
if isinstance(cur, str):
  print(cur)
PY
}

json_get_bool_py() {
  local file="$1" path="$2"
  python3 - "$file" "$path" <<'PY'
import json, sys
file, path = sys.argv[1], sys.argv[2]
with open(file, "r", encoding="utf-8") as f:
  data = json.load(f)
cur = data
for k in path.split("."):
  if isinstance(cur, dict) and k in cur:
    cur = cur[k]
  else:
    cur = None
    break
if isinstance(cur, bool):
  print("true" if cur else "false")
PY
}

json_get_array_py() {
  local file="$1" path="$2"
  python3 - "$file" "$path" <<'PY'
import json, sys
file, path = sys.argv[1], sys.argv[2]
with open(file, "r", encoding="utf-8") as f:
  data = json.load(f)
cur = data
for k in path.split("."):
  if isinstance(cur, dict) and k in cur:
    cur = cur[k]
  else:
    cur = None
    break
if isinstance(cur, list):
  for x in cur:
    if isinstance(x, str):
      print(x)
PY
}
```

并提供统一入口（自动选择 python3 或 fallback）：

```bash
json_get_string() {
  local file="$1" path="$2"
  if have_python3; then json_get_string_py "$file" "$path"; else echo ""; fi
}
json_get_bool() {
  local file="$1" path="$2"
  if have_python3; then json_get_bool_py "$file" "$path"; else echo ""; fi
}
json_get_array() {
  local file="$1" path="$2"
  if have_python3; then json_get_array_py "$file" "$path"; else echo ""; fi
}
```

> fallback：先不在 lib/json.sh 内实现，保持 `bin/mfds` 原有 awk 解析作为 fallback（下一步接入时做）。

- [ ] **Step 2: 在 `bin/mfds` 顶部 source lib/json.sh**

在 `repo_root()` 可用之后（或在 main 里计算 root 后）加入：

```bash
source "$(repo_root)/lib/json.sh"
```

若担心路径未定义，可在脚本最开头计算 `ROOT="$(repo_root)"` 再 source。

- [ ] **Step 3: 将 apply-config 的解析改为优先 json_get_*，无 python3 时 fallback 旧逻辑**

在 `cmd_apply_config` 读取配置处：

```bash
schema_v="$(json_get_string "${file}" "schema_version")"
[[ -z "${schema_v}" ]] && schema_v="$(config_schema_version "${file}")"
```

数组字段同理：

```bash
while IFS= read -r _line; do ...; done <<< "$(json_get_array "${file}" "brew.taps")"
[[ ${#brew_taps[@]} -eq 0 ]] && ...fallback config_read_array "taps"
```

> fallback 规则：仅当 python3 不可用（或返回空）才走旧解析。

- [ ] **Step 4: clean-config 同样接入 json_get_*（读取 brew/vscode/apps）**

- [ ] **Step 5: 冒烟测试**

Run:
```bash
./bin/mfds export-config --out /tmp/mfds-config.json
python3 -m json.tool /tmp/mfds-config.json >/dev/null
./bin/mfds apply-config --file /tmp/mfds-config.json --dry-run
./bin/mfds clean-config --file /tmp/mfds-config.json --yes
```

Expected:
- 三条命令都能正常运行

- [ ] **Step 6: Commit**

Run:
```bash
git add lib/json.sh bin/mfds
git commit -m "refactor: prefer python3 json parsing with fallback"
```

---

## Task 2: 外置 cleaning rules（modules/cleaning/rules.json）

**Files:**
- Create: `modules/cleaning/rules.json`
- Modify: `bin/mfds`

- [ ] **Step 1: 新增 rules.json**

创建 `modules/cleaning/rules.json`：

```json
{
  "known_bad_casks": ["docker-desktop"],
  "duplicate_cask_groups": [
    { "id": "quicklook-video", "prefer": "qlvideo", "items": ["qlvideo", "quicklook-video"] }
  ],
  "ai_vscode_extensions": ["anthropic.claude-code", "github.copilot", "github.copilot-chat"]
}
```

- [ ] **Step 2: 在 clean-config 中读取 rules.json**

使用 `json_get_array` 读取：
- `known_bad_casks`
- `ai_vscode_extensions`
- `duplicate_cask_groups` v1 可先不完全解析，先 hardcode quicklook 组的 prefer/成员（或用 python3 解析整个对象列表）；推荐用 python3：

```bash
python3 - <<'PY'
# 读取 duplicate_cask_groups 输出为三列：id prefer items...
PY
```

无 python3 时：回退到内置默认规则（docker-desktop + quicklook + AI 扩展）。

- [ ] **Step 3: 更新 report：标注 rules 来源**

报告里增加一行：
- `rules: modules/cleaning/rules.json` 或 `rules: built-in fallback`

- [ ] **Step 4: 冒烟**

Run:
```bash
./bin/mfds clean-config --file /tmp/mfds-config.json --yes
```

- [ ] **Step 5: Commit**

Run:
```bash
git add modules/cleaning/rules.json bin/mfds
git commit -m "refactor: externalize cleaning rules"
```

---

## Task 3: 拆分 bin/mfds（lib/）

**Files:**
- Create: `lib/log.sh`
- Create: `lib/brew.sh`
- Create: `lib/cleaning.sh`
- Modify: `bin/mfds`

### 原则
只做“移动与 source”，不改行为；每移动一块就冒烟一次。

- [ ] **Step 1: 抽 log/prompt/die 到 lib/log.sh**

把 `log/die/prompt` 复制到 `lib/log.sh` 并在 `bin/mfds` 改为 source 后使用。

- [ ] **Step 2: 抽 brew helpers 到 lib/brew.sh**

把 `ensure_cmd/load_brew_shellenv/bootstrap_macos/ensure_brew_formula` 等移动。

- [ ] **Step 3: 抽 clean-config helpers 到 lib/cleaning.sh**

把 `is_ai_vscode_extension`、clean-config 规则应用、report/proposed 写入逻辑移动。

- [ ] **Step 4: 冒烟**

Run:
```bash
./bin/mfds self-test
./bin/mfds export-config --out /tmp/mfds-config.json
./bin/mfds clean-config --file /tmp/mfds-config.json --yes
./bin/mfds apply-config --file /tmp/mfds-config.json --dry-run
```

- [ ] **Step 5: Commit**

Run:
```bash
git add lib bin/mfds
git commit -m "refactor: split mfds into libs"
```

---

## Plan Self-Review

1) Spec coverage：三项优化按顺序实现 ✅  
2) Placeholder scan：每步包含具体文件/代码/命令 ✅  
3) bash 3.2：不引入 bash4 特性；python3 可选 ✅  

---

## Execution Handoff

计划已保存到 `docs/superpowers/plans/2026-04-27-mfds-json-rules-lib-refactor.md`。

两种执行方式：
1) **Subagent-Driven（推荐）**
2) **Inline Execution**

你想用哪一种？

