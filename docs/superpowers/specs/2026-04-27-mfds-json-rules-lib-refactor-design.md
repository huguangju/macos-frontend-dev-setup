# mfds：JSON 解析 / 清洗规则外置 / 脚本拆分（可维护性优化）设计

日期：2026-04-27  
适用项目：macos-frontend-dev-setup（mfds）  
目标：在保持 **macOS bash 3.2 兼容** 的前提下，按顺序完成 3 项优化：  
1) JSON 解析优先 python3（fallback awk/sed）  
2) clean rules 外置到 `modules/cleaning/rules.json`  
3) 拆分 `bin/mfds` 为 lib + commands（降低回归风险）  

---

## 1. 背景与痛点

当前 `apply-config` / `clean-config` 对 JSON 的读取在部分场景依赖“稳定格式 + awk/sed 扫描”。一旦用户手动格式化/编辑 JSON，可能出现：
- 读取错字段（同名 key：`items/recommended/enabled` 等）
- 解析失败且报错不够直观

同时，cleaning 的“通用问题”规则目前有写死进脚本的风险，不利于不同用户/团队维护不同偏好。

另外 `bin/mfds` 趋于单文件巨型脚本，维护成本高、回归风险增加。

---

## 2. 目标与非目标

### 2.1 目标

1) **更可靠的 JSON 解析**  
`apply-config` / `clean-config` / `export-config --clean` 等涉及 JSON 的命令，在存在 `python3` 时优先用 `python3` 精确解析 JSON；缺失 `python3` 时保留现有 awk/sed fallback。

2) **通用 cleaning 规则外置、可配置**  
把“通用问题”清洗规则抽到 `modules/cleaning/rules.json`（例如：known-bad casks、重复组、AI 扩展识别列表），避免把个人偏好写死在代码里。

3) **脚本拆分，提高可维护性**  
把 `bin/mfds` 中的通用能力按职责拆到 `lib/`（日志/JSON/clean/brew/state），`bin/mfds` 保持命令/参数兼容，仅作为分发入口。

### 2.2 非目标

- 不改变现有 CLI 行为与参数语义（对外兼容）
- 不强制依赖 python3（只是优先使用）
- 不在本轮引入外部 LLM 调用（只做工程化基础）

---

## 3. 优化 1：JSON 解析优先 python3（fallback awk/sed）

### 3.1 设计

新增统一 JSON 读取 API（内部函数），支持：
- `json_get_string <file> <path>`
- `json_get_bool <file> <path>`
- `json_get_array <file> <path>`

其中 `<path>` 使用点号路径：
- `schema_version`
- `brew.taps`
- `brew.formulae`
- `brew.casks`
- `node.preferred_manager`
- `vscode.extensions.recommended`
- `applications.enabled`
- `applications.items`

策略：
1) 若存在 `python3`：用 `json.load()` 解析，并按 path 精确取值  
2) 否则：回退到现有 `config_read_*`（稳定格式 awk/sed）

### 3.2 风险与应对

- 风险：用户机器没有 python3  
  - 应对：fallback 维持现有解析逻辑
- 风险：path 取值失败（字段缺失）  
  - 应对：返回空/默认值，并在调用方做兜底（例如 node_pref 默认 fnm）

---

## 4. 优化 2：clean rules 外置到 modules/cleaning/rules.json

### 4.1 设计

新增文件：`modules/cleaning/rules.json`（v1）

```json
{
  "known_bad_casks": ["docker-desktop"],
  "duplicate_cask_groups": [
    { "id": "quicklook-video", "prefer": "qlvideo", "items": ["qlvideo", "quicklook-video"] }
  ],
  "ai_vscode_extensions": ["anthropic.claude-code", "github.copilot", "github.copilot-chat"]
}
```

`clean-config` 的通用净化只消费这份规则：
- known_bad_casks：直接移除（proposed 中移除，report 解释）
- duplicate_cask_groups：只在“组内同时存在多个”时去重并保留 prefer
- ai_vscode_extensions：用于将 AI 扩展从 recommended 移到 optional（或保持 optional）

读取策略：
1) python3 可用：使用 python 读取 rules.json  
2) python3 不可用：使用脚本内置“最小默认规则”（保证功能不丢）

### 4.2 原则

- rules.json 仅包含**通用问题**；个性化建议只写入 report，不自动修改
- 用户/团队可维护 rules.json 来适配自己的通用规则（例如额外的重复组）

---

## 5. 优化 3：拆分 bin/mfds（lib/）

### 5.1 目标结构

```
bin/mfds
lib/
  log.sh
  json.sh
  brew.sh
  cleaning.sh
  state.sh
commands/
  export_config.sh
  apply_config.sh
  clean_config.sh
  audit.sh
  install.sh
  self_test.sh
  resume.sh
```

> v1 可先拆 lib，不强制拆 commands；以最小改动为准。

### 5.2 约束

- 对外命令/参数完全不变
- `bin/mfds` 继续兼容 bash 3.2
- 每次拆分后立刻通过 `mfds self-test` + `export/apply/clean --dry-run` 冒烟

---

## 6. 验收标准（DoD）

1) 在用户手动格式化后的 JSON 上，`apply-config` 仍能正确解析并执行 dry-run（优先 python3）。
2) `modules/cleaning/rules.json` 存在时，`clean-config` 读取并应用通用净化规则；缺失时回退到内置规则。
3) `bin/mfds` 拆分后所有现有命令均可用；`mfds self-test` 通过。

