# mfds resume + self-test Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 为 `macos-frontend-dev-setup` 的 `bin/mfds` 补齐 `resume`（仅重试失败模块）与 `self-test`（只读/无副作用验收），并将 `~/.mfds/state.json` 升级为 v2 以支撑渐进式继续。

**Architecture:** 在 `bin/mfds` 内新增 state v2 的“整文件重写”写入逻辑，保证 JSON 格式可预测；`resume` 通过扫描 state.json 找出 failed 模块并顺序重试；`self-test` 运行 help/doctor/audit/（内部 dry-run 默认模块）并输出 PASS/FAIL 汇总。

**Tech Stack:** Bash（兼容 macOS bash 3.2）、Homebrew、awk/sed（用于解析稳定格式的 state.json），不引入 jq 作为硬依赖。

---

## File Structure / Touch Points

**Modify**
- `bin/mfds`：新增 `resume`、`self-test` 子命令；新增 state v2 写入/读取函数；安装模块时写入逐模块状态；resume 重试失败模块。
- `README.md`：补充 `mfds resume`、`mfds self-test` 用法说明（简短）。

**No new runtime dependencies**
- 不新增 jq；只依赖 macOS 常见的 `awk/sed`.

---

## Task 1: 升级 state.json 到 v2（整文件重写）并记录模块结果

**Files:**
- Modify: `bin/mfds`

### 设计要点（实现约束）
- 不能做复杂 JSON in-place 编辑（容易坏/依赖 jq）；采用“读入旧状态 → 内存结构 → 覆盖写回”的简化方式。
- 为了让 resume 可稳定解析，state.json 的输出格式要固定（缩进、字段名、顺序尽量稳定）。
- 模块状态只需要：`ok/failed/skipped`，并记录时间戳与可选 error 摘要。

- [ ] **Step 1: 在 `bin/mfds` 增加 state v2 初始化与写回函数**

在 `ensure_state_file()` 下方新增（或替换 ensure_state_file 为 v2 逻辑）：

```bash
state_v2_init() {
  mkdir -p "${MFDS_HOME}"
  if [[ ! -f "${MFDS_STATE_FILE}" ]]; then
    cat > "${MFDS_STATE_FILE}" <<EOF
{
  "version": 2,
  "updated_at": "$(date -u +%FT%TZ)",
  "last_profile": "",
  "last_modules": [],
  "modules": {}
}
EOF
  fi
}

state_v2_write() {
  # 参数：
  #  1) last_profile
  #  2) last_modules_json 形如：["base","ide"]
  #  3) modules_block_json 形如：
  #     {
  #       "base": {"status":"ok","ts":"..."},
  #       "frontend-runtime": {"status":"failed","ts":"...","error":"..."}
  #     }
  local last_profile="$1"
  local last_modules_json="$2"
  local modules_block_json="$3"

  cat > "${MFDS_STATE_FILE}" <<EOF
{
  "version": 2,
  "updated_at": "$(date -u +%FT%TZ)",
  "last_profile": "${last_profile}",
  "last_modules": ${last_modules_json},
  "modules": ${modules_block_json}
}
EOF
}
```

- [ ] **Step 2: 在 install 启动时把“本次选择的模块列表”写入 state（状态先置空/继承旧值）**

新增一个 helper 生成 modules json array：

```bash
json_array_from_list() {
  local arr=("$@")
  local out="["
  local i
  for ((i=0; i<${#arr[@]}; i++)); do
    [[ $i -gt 0 ]] && out+=","
    out+="\"${arr[$i]}\""
  done
  out+="]"
  printf '%s' "${out}"
}
```

在 `cmd_install()` 选好 `selected_modules` 后，且在真正执行之前调用：

```bash
state_v2_init
local lm
lm="$(json_array_from_list "${selected_modules[@]}")"
# 初始 modules block 为空对象，后续逐模块执行时再写入（Step 3）
state_v2_write "${profile}" "${lm}" "{}"
```

- [ ] **Step 3: 逐模块执行时记录 ok/failed**

把模块安装循环改成捕获 exit code，并在 state.json 里累积 modules block。实现策略：
- 在 bash 内维护一个字符串 `modules_block_json`（初始 `{}`）
- 每个模块执行后，向这个 json 追加一个条目（通过“重写整个文件”的方式写回）

新增两个 helper（字符串拼接，不做去重，允许覆盖）：

```bash
json_escape_simple() {
  # 仅用于 error 字段的最小转义
  printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'
}

modules_block_add() {
  # 参数：1) 当前 modules_block_json 2) module_id 3) status 4) error(optional)
  local cur="$1"
  local id="$2"
  local status="$3"
  local err="${4:-}"
  local ts
  ts="$(date -u +%FT%TZ)"

  local entry
  if [[ -n "${err}" ]]; then
    err="$(json_escape_simple "${err}")"
    entry="\"${id}\": {\"status\":\"${status}\",\"ts\":\"${ts}\",\"error\":\"${err}\"}"
  else
    entry="\"${id}\": {\"status\":\"${status}\",\"ts\":\"${ts}\"}"
  fi

  # cur 形如 {} 或 {"a":{...},"b":{...}}
  if [[ "${cur}" == "{}" ]]; then
    printf '{%s}' "${entry}"
  else
    # 去掉末尾 } 再追加
    printf '%s' "${cur}" | sed 's/}$//' | awk -v e="${entry}" '{printf "%s,%s}", $0, e}' | sed 's/})$/}/'
  fi
}
```

在模块循环中：

```bash
local modules_block="{}"
for m in "${selected_modules[@]}"; do
  if [[ "${dry_run}" == "true" ]]; then
    mfds_dry_run_module "${m}" "${root}"
    modules_block="$(modules_block_add "${modules_block}" "${m}" "skipped" "")"
  else
    if brew_bundle_module "${m}" "${root}"; then
      modules_block="$(modules_block_add "${modules_block}" "${m}" "ok" "")"
    else
      modules_block="$(modules_block_add "${modules_block}" "${m}" "failed" "brew bundle failed")"
    fi
  fi
  state_v2_write "${profile}" "${lm}" "${modules_block}"
done
```

> 说明：这里的失败摘要先用固定字符串，避免抓取过长输出；后续如需可取日志最后一行作为 error。

- [ ] **Step 4: 冒烟测试 state.json 是否生成 v2**

Run:
```bash
./bin/mfds install --dry-run
cat ~/.mfds/state.json | head -n 30
```

Expected:
- `"version": 2`
- 有 `last_profile`、`last_modules`、`modules`

- [ ] **Step 5: Commit**

Run:
```bash
git add bin/mfds
git commit -m "feat: state v2 with per-module status"
```

---

## Task 2: 实现 `mfds resume`（仅重试 failed）

**Files:**
- Modify: `bin/mfds`
- Modify: `README.md`（简短加一段）

- [ ] **Step 1: 增加从 state.json 提取 failed 模块的解析函数（awk）**

由于 state.json 是我们自己写出的稳定格式，可以用 awk 扫描：

```bash
state_v2_failed_modules() {
  if [[ ! -f "${MFDS_STATE_FILE}" ]]; then
    return 0
  fi
  awk '
    BEGIN{in_modules=0; cur=""}
    /"modules"[[:space:]]*:[[:space:]]*{/ {in_modules=1; next}
    in_modules==1 && match($0, /^[[:space:]]*"([^"]+)"[[:space:]]*:[[:space:]]*{/, m) {cur=m[1]}
    in_modules==1 && /"status"[[:space:]]*:[[:space:]]*"failed"/ { if(cur!=""){print cur} }
    in_modules==1 && /^[[:space:]]*}[[:space:]]*$/ { next }
  ' "${MFDS_STATE_FILE}" | sed '/^modules$/d' || true
}
```

- [ ] **Step 2: 新增 `cmd_resume`：读取 failed 列表并逐个重试**

```bash
cmd_resume() {
  state_v2_init

  local failed=()
  while IFS= read -r line; do
    [[ -z "${line}" ]] && continue
    failed+=("${line}")
  done < <(state_v2_failed_modules)

  if [[ "${#failed[@]}" -eq 0 ]]; then
    echo "mfds resume"
    echo "✓ 未发现失败模块，无需继续。"
    return 0
  fi

  echo "mfds resume"
  echo "将重试失败模块：${failed[*]}"

  if ! is_darwin; then
    die "resume 仅支持 macOS（Darwin）。当前系统：$(uname -s)"
  fi

  bootstrap_macos

  local root
  root="$(repo_root)"

  # 读取 last_profile/last_modules 这里不强依赖（本次只跑 failed）
  local lm
  lm="$(json_array_from_list "${failed[@]}")"
  local modules_block="{}"
  local m
  for m in "${failed[@]}"; do
    if brew_bundle_module "${m}" "${root}"; then
      modules_block="$(modules_block_add "${modules_block}" "${m}" "ok" "")"
    else
      modules_block="$(modules_block_add "${modules_block}" "${m}" "failed" "brew bundle failed")"
    fi
    state_v2_write "resume" "${lm}" "${modules_block}"
  done
}
```

- [ ] **Step 3: 注册命令 & 更新 usage**

在 `usage()` 增加：
```
  mfds resume         继续上次失败的模块（仅重试 failed）
  mfds self-test      运行只读自检（help/doctor/audit/dry-run）
```

在 `main()` case 增加：
```bash
resume) cmd_resume "$@" ;;
self-test|selftest) cmd_self_test "$@" ;;
```

并把 install 菜单里的 resume 分支从“未实现”改为调用 `cmd_resume`：

```bash
4) cmd_resume; return 0 ;;
```

- [ ] **Step 4: README 补充 resume 用法（简短）**

在 README 增加：
```bash
./bin/mfds resume
```

- [ ] **Step 5: 冒烟测试**

Run:
```bash
./bin/mfds resume
```

Expected:
- 若没有 failed：输出“无需继续”
- 若有 failed：会尝试安装并更新 state

- [ ] **Step 6: Commit**

Run:
```bash
git add bin/mfds README.md
git commit -m "feat: add resume to retry failed modules"
```

---

## Task 3: 实现 `mfds self-test`（只读/无副作用）

**Files:**
- Modify: `bin/mfds`
- Modify: `README.md`

### self-test 约束
- 不触发 brew install / brew bundle install
- 不写 `~/.zshrc`
- 不写 `~/.mfds/state.json`（允许写日志）
- 允许生成新的 audit-output 目录（只读导出）

- [ ] **Step 1: 新增 `cmd_self_test`**

实现策略：调用已有函数，并用 exit code 判断 PASS/FAIL。

```bash
cmd_self_test() {
  echo "mfds self-test"
  local ok=1

  echo "[1/4] help ..."
  cmd_help >/dev/null 2>&1 || ok=0
  echo "  -> $([[ ${ok} -eq 1 ]] && echo PASS || echo FAIL)"

  echo "[2/4] doctor ..."
  cmd_doctor >/dev/null 2>&1 || ok=0
  echo "  -> $([[ ${ok} -eq 1 ]] && echo PASS || echo FAIL)"

  echo "[3/4] audit ..."
  cmd_audit >/dev/null 2>&1 || ok=0
  echo "  -> $([[ ${ok} -eq 1 ]] && echo PASS || echo FAIL)"

  echo "[4/4] install --dry-run (default modules) ..."
  # 复用 dry-run 模块逻辑，但避免交互：直接跑默认模块
  local root
  root="$(repo_root)"
  local m
  while IFS= read -r m; do
    mfds_dry_run_module "${m}" "${root}" >/dev/null 2>&1 || ok=0
  done < <(modules_default)
  echo "  -> $([[ ${ok} -eq 1 ]] && echo PASS || echo FAIL)"

  if [[ ${ok} -eq 1 ]]; then
    echo "✅ self-test PASS：核心流程可用（如需更谨慎，先在新机跑 dry-run 再 install）"
    return 0
  fi
  echo "❌ self-test FAIL：请查看日志：${MFDS_CURRENT_LOG}"
  return 1
}
```

> 说明：这里用 PASS/FAIL 文本即可；不引入 emoji 也可以，按你偏好调整。

- [ ] **Step 2: README 增加 self-test 用法**

```bash
./bin/mfds self-test
```

- [ ] **Step 3: 冒烟测试**

Run:
```bash
./bin/mfds self-test
echo $?
```

Expected:
- 退出码 0（若 brew/audit 在当前环境可用）
- 若失败，能提示日志位置

- [ ] **Step 4: Commit**

Run:
```bash
git add bin/mfds README.md
git commit -m "feat: add self-test command"
```

---

## Plan Self-Review

1) **Spec coverage**
- resume：仅重试 failed ✅（Task 2）
- self-test：help/doctor/audit/dry-run ✅（Task 3）
- state v2：按模块记录状态 ✅（Task 1）

2) **No placeholders**
- 所有步骤都有具体函数/代码块与命令 ✅

3) **一致性**
- 命令名：`resume`、`self-test` ✅
- state.json 路径：`~/.mfds/state.json` ✅

---

## Execution Handoff

计划已保存到 `docs/superpowers/plans/2026-04-27-mfds-resume-selftest.md`。

两种执行方式：
1) **Subagent-Driven（推荐）**
2) **Inline Execution**

你想用哪一种？

