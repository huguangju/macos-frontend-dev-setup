# mfds：clean-config（生成建议报告并需确认后输出 cleaned.json）设计

日期：2026-04-27  
适用项目：macos-frontend-dev-setup（mfds）  
目标：对 `export-config` 生成的 **raw JSON** 做“可解释的净化建议”，先生成建议报告与候选配置，用户确认后再落地 `cleaned.json`。  

## 1. 背景

`mfds export-config --clean` 只能做少量“通用问题”净化（例如已知冲突项、formulae 降噪），但每个人的环境与偏好不同：
- 不适合把过多“个人取舍”写死在代码里
- 需要一个“可解释 + 可交互确认”的清洗流程

因此新增 `mfds clean-config`：对已有 config 做分析、输出报告，并在用户确认后生成 cleaned。

## 2. 目标与非目标

### 2.1 目标

1. 输入：`schema_version=1` 的 mfds 配置 JSON（通常是 raw）
2. 输出：
   - `*.clean-report.md`：建议报告（解释每条建议、风险与影响）
   - `*.clean-proposed.json`：候选 cleaned（仅在用户确认后写出最终 cleaned）
   - `*.cleaned.json`：用户确认后生成的净化配置
3. 交互确认：
   - 默认在终端给出摘要并询问是否生成 `cleaned.json`
   - 支持 `--yes` 直接确认（用于脚本/CI）
4. “通用规则”默认可自动纳入 proposed（仍会写入报告）：
   - 已知坏项/冲突项移除（例如 `docker-desktop`）
   - formulae 降噪（默认 `brew leaves`；若 brew 不可用则回退到原 formulae 并在报告提示）
   - 重复项去重（仅当同时存在时处理；如 quicklook-video vs qlvideo）

### 2.2 非目标

- 不集成外部 AI/LLM 调用（v1 不依赖 token/network）
  - 后续可扩展 `clean-config --ai` 或 `mfds ai-clean`（v2）
- 不导出/导入任何敏感凭据（与 export/apply 规则一致）

## 3. 命令设计

### 3.1 `mfds clean-config`

用法：

```bash
./bin/mfds clean-config --file mfds-config.raw.json
./bin/mfds clean-config --file mfds-config.raw.json --out mfds-config
./bin/mfds clean-config --file mfds-config.raw.json --yes
```

参数：
- `--file <path>`：必填，输入 config（schema_version=1）
- `--out <base>`：可选，输出基名（默认与输入同目录同基名）
- `--yes`：跳过交互，直接写出 `cleaned.json`
- `--formulae-mode leaves|keep`：默认 `leaves`
  - `leaves`：优先使用 `brew leaves` 生成 top-level formulae
  - `keep`：保持原 `brew.formulae` 不变

输出文件命名：
- `<base>.clean-report.md`
- `<base>.clean-proposed.json`
- `<base>.cleaned.json`（确认后生成）

### 3.2 `mfds export-config --clean` 与 clean-config 的关系

- `export-config --clean`：只做少量“通用净化”，直接产出 raw + cleaned（便捷模式）
- `clean-config`：更偏“审计/建议/可解释”，并要求确认后生成 cleaned（审慎模式）

## 4. 规则与可维护性

### 4.1 规则文件（可选，但推荐）

新增规则文件（后续实现）：
- `modules/cleaning/rules.json`

字段建议：
```json
{
  "known_bad_casks": ["docker-desktop"],
  "duplicate_cask_groups": [
    { "id": "quicklook-video", "prefer": "qlvideo", "items": ["qlvideo", "quicklook-video"] }
  ],
  "ai_vscode_extensions": ["anthropic.claude-code", "github.copilot-chat", "github.copilot"]
}
```

> v1 可先把规则内置在脚本中，后续再迁移到 rules.json；但设计目标是“可配置”。

## 5. 报告格式（clean-report.md）

报告需要包含：
- 输入文件路径、生成时间、schema_version
- 变更摘要（将移除/将替换/将保留）
- 每条变更的原因与风险说明
- “需要你确认”的提示（以及如何用 `--yes` 跳过）

## 6. 验收标准（DoD）

1. `mfds clean-config --file raw.json` 能生成 report + proposed。
2. 未确认时不生成 `cleaned.json`；确认后生成 `cleaned.json`。
3. `--yes` 可无交互生成 `cleaned.json`。
4. 默认 `--formulae-mode leaves`：brew 可用则使用 `brew leaves`；brew 不可用则回退并在报告提示。

