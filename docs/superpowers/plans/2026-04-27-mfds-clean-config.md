# mfds clean-config Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 新增 `mfds clean-config`：对 `export-config` 生成的 raw JSON 配置输出“可解释的净化建议报告”，并在用户确认后生成 `cleaned.json`，支持 `--yes` 与 `--formulae-mode leaves|keep`。

**Architecture:** 在 `bin/mfds` 内实现一个轻量的“建议引擎”：复用现有 JSON 稳定格式解析函数（awk/sed），对 brew/casks/vscode/apps 做通用净化与可选建议，生成三件套：`clean-report.md`、`clean-proposed.json`、（确认后）`cleaned.json`。v1 不调用外部 AI 服务，不引入 jq；规则先内置，后续可迁移到 `modules/cleaning/rules.json`。

**Tech Stack:** Bash（macOS bash 3.2 兼容）、awk/sed、mktemp、Homebrew（可选：仅用于 `brew leaves`）

---

## File Structure / Touch Points

**Modify**
- `bin/mfds`：新增子命令 `clean-config`，实现参数解析、净化建议、输出报告、交互确认与生成 cleaned。
- `README.md`：补充 clean-config 用法（简短）。
- `README.en.md`：同步补充（简短）。

**Optional Create**
- `modules/cleaning/rules.json`：v2 迁移目标，本计划 v1 不强制创建。

---

## Task 1: 添加命令入口与参数解析（无业务逻辑）

**Files:**
- Modify: `bin/mfds`

- [ ] **Step 1: 更新 usage()**

在 `usage()` 增加一行：
```bash
  mfds clean-config   生成净化建议报告，并确认后输出 cleaned.json
```

并在 usage 末尾加参数说明：
```bash
clean-config 参数：
  --file <path>               （必填）输入 raw 配置 JSON（schema_version=1）
  --out <base>                输出基名（默认：与输入同目录同基名）
  --yes                       跳过交互确认，直接生成 cleaned.json
  --formulae-mode leaves|keep formulae 净化策略（默认 leaves）
```

- [ ] **Step 2: main() 增加分发**

在 `main()` 的 case 增加：
```bash
clean-config) cmd_clean_config "$@" ;;
```

- [ ] **Step 3: 新增 cmd_clean_config stub**

先实现参数解析与文件存在性校验（不生成文件，先 exit 1）：
```bash
cmd_clean_config() {
  local file="" out="" yes="false" formulae_mode="leaves"
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --file) file="${2:-}"; shift 2 ;;
      --out) out="${2:-}"; shift 2 ;;
      --yes) yes="true"; shift ;;
      --formulae-mode) formulae_mode="${2:-}"; shift 2 ;;
      *) die "未知参数：$1" ;;
    esac
  done
  [[ -n "${file}" ]] || die "clean-config：--file 为必填参数"
  [[ -f "${file}" ]] || die "clean-config：配置文件不存在：${file}"
  case "${formulae_mode}" in leaves|keep) ;; *) die "--formulae-mode 仅支持 leaves|keep" ;; esac
  echo "mfds clean-config：尚未实现" >&2
  return 1
}
```

- [ ] **Step 4: Commit**

Run:
```bash
git add bin/mfds
git commit -m "feat: add clean-config command skeleton"
```

---

## Task 2: 实现净化建议引擎（生成 report + proposed）

**Files:**
- Modify: `bin/mfds`

### 关键约束
- v1 不调用外部 AI
- 不引入 jq
- 只对“通用问题”做自动净化，其余写入 report 作为建议

- [ ] **Step 1: 复用/补齐 JSON 解析函数**

复用 `apply-config` 已有的函数（如 `config_schema_version` / `config_read_string` / `config_read_array` / `config_read_bool`）。
确保 `clean-config` 能读取：
- brew: taps/formulae/casks
- node: preferred_manager
- vscode: recommended/optional（若输入是 raw，可能只有 recommended 或结构不同：需要容错）
- applications: enabled/items

如发现 raw 文件是 `export-config` 生成的结构（vscode 已分 recommended/optional），直接读取；否则将 `code --list-extensions` 的整体数组视作 recommended。

- [ ] **Step 2: 计算输出基名**

规则：
- 若用户传 `--out /path/base`：基名为该值
- 否则使用输入文件去掉扩展名：
  - `foo.json` → `foo`
  - `foo.raw.json` → `foo.raw`（不强制改名，保持简单）

输出：
- `${base}.clean-report.md`
- `${base}.clean-proposed.json`
- `${base}.cleaned.json`（确认后）

- [ ] **Step 3: 通用净化规则实现（proposed.json）**

#### 3.1 formulae
- `--formulae-mode=leaves`：
  - 若 `brew` 可用：`brew leaves` 作为 proposed 的 formulae
  - 否则：回退为输入的 `brew.formulae`（并在 report 提示 brew 不可用）
- `--formulae-mode=keep`：直接沿用输入 formulae

#### 3.2 casks
自动移除（如存在）：
- `docker-desktop`

重复组（仅当两个都存在时处理）：
- `qlvideo` vs `quicklook-video`：保留 `qlvideo`，移除 `quicklook-video`

> 注意：这些规则应写在函数里，且 report 里必须说明“为什么”。

#### 3.3 vscode extensions
- AI 扩展保持为 optional：
  - `anthropic.claude-code`
  - `github.copilot`
  - `github.copilot-chat`
- 对输入里处于 recommended 的 AI 扩展，建议移动到 optional（proposed 中执行移动，report 说明）

- [ ] **Step 4: 生成 clean-report.md**

报告至少包含：
- 输入文件
- 输出文件路径
- 变更摘要（removed / moved / formulae-mode）
- 风险说明：
  - formulae leaves 可能遗漏某些你手动安装但不在 leaves 的工具（概率低，但需提示）
  - cask 移除为“已知坏项/重复项”
- 下一步提示：
  - 查看 proposed
  - 确认后生成 cleaned

- [ ] **Step 5: 生成 clean-proposed.json**

要求：
- schema_version=1
- meta 中增加 notes 字段：
  - `notes: "proposed by clean-config ..."`
- 其余字段尽量保持输入（applications/items 不改）

输出 JSON 格式要求保持与 export-config 相同：数组一项一行（复用 `json_array_multiline`）。

- [ ] **Step 6: 冒烟测试（本仓库已有 sample config）**

Run:
```bash
./bin/mfds export-config --out /tmp/mfds-config.json
./bin/mfds clean-config --file /tmp/mfds-config.json --formulae-mode keep
ls -la /tmp | grep mfds-config
```

Expected:
- 生成 `.clean-report.md` 与 `.clean-proposed.json`
- 不生成 `.cleaned.json`（未确认）

- [ ] **Step 7: Commit**

Run:
```bash
git add bin/mfds
git commit -m "feat: clean-config generates report and proposed config"
```

---

## Task 3: 交互确认与 `--yes`（生成 cleaned.json）

**Files:**
- Modify: `bin/mfds`

- [ ] **Step 1: 默认交互询问**

在生成 report + proposed 后：
- 打印摘要（例如移除哪些 cask、formulae-mode 等）
- 提示：
  - `是否生成 cleaned.json？(y/N)`
- 若用户输入 `y/Y/yes`：将 proposed 复制为 cleaned（或重新写一次 cleaned，建议直接复制 proposed）

- [ ] **Step 2: 实现 --yes**

当 `--yes` 时跳过交互，直接生成 cleaned。

- [ ] **Step 3: 冒烟测试**

Run:
```bash
./bin/mfds clean-config --file /tmp/mfds-config.json --yes
ls -la /tmp | grep cleaned
```

Expected:
- 生成 `.cleaned.json`

- [ ] **Step 4: Commit**

Run:
```bash
git add bin/mfds
git commit -m "feat: clean-config confirmation and --yes"
```

---

## Task 4: README 文档补充

**Files:**
- Modify: `README.md`
- Modify: `README.en.md`

- [ ] **Step 1: 中文 README 增加用法示例**

```bash
./bin/mfds clean-config --file mfds-config.raw.json
./bin/mfds clean-config --file mfds-config.raw.json --yes
```

- [ ] **Step 2: 英文 README 同步**

- [ ] **Step 3: Commit**

Run:
```bash
git add README.md README.en.md
git commit -m "docs: add clean-config usage"
```

---

## Plan Self-Review

1) **Spec coverage**
- report + proposed + confirm->cleaned ✅（Task 2/3）
- --yes ✅（Task 3）
- formulae-mode leaves|keep ✅（Task 2/3）

2) **Placeholder scan**
- 每步含具体代码块与命令 ✅

3) **Compatibility**
- awk 不使用 match 的第三参数数组 ✅（macOS awk 兼容）

---

## Execution Handoff

计划已保存到 `docs/superpowers/plans/2026-04-27-mfds-clean-config.md`。

两种执行方式：
1) **Subagent-Driven（推荐）**
2) **Inline Execution**

你想用哪一种？

