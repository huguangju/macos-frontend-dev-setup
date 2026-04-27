# mfds：resume + self-test 设计补充

日期：2026-04-27  
适用项目：macos-frontend-dev-setup（mfds）  
目标：补齐“渐进式继续（resume）”与“自检（self-test）”，提高可用性与可测试性  

## 1. 背景

当前 `mfds install` 已具备：
- 交互式选择模块 / profile
- dry-run 预演（不改系统）

但仍缺少：
1) **resume（渐进式继续）**：目前为占位  
2) **self-test（自检）**：缺少一键跑完“只读/无副作用”验收流程的命令  

本设计在不引入复杂依赖（尽量不依赖 jq）的前提下补齐上述能力。

## 2. 目标与非目标

### 2.1 目标

1. 新增 `mfds resume`（或 `mfds install` 的 resume 分支）：
   - 默认行为：**仅重试上次失败的模块**（用户已确认）
   - 可选行为：未来可扩展为继续未完成项、全量重跑（本次不做）
2. 新增 `mfds self-test`：
   - 自动执行一组“只读/无副作用”的检查步骤
   - 输出 PASS/FAIL 汇总，并指向日志/产物目录
3. 升级 `~/.mfds/state.json`：
   - 从“仅记录 last run”升级为“按模块记录结果”，用于 resume 与可观测性

### 2.2 非目标

- 不做 GUI
- 不引入 jq 作为硬依赖（可选使用系统自带 python3 解析 JSON 也不作为硬依赖）
- 不实现“自动智能推断未完成项”（本次只重试 failed）

## 3. 命令设计

### 3.1 `mfds resume`

语义：读取 `~/.mfds/state.json`，找到上次执行标记为 `failed` 的模块，按顺序重新执行安装。

默认规则（用户确认）：
- **仅继续失败项**
- 若不存在失败项：提示“无失败项”，正常退出 0

输出：
- 逐模块打印重试结果
- 更新 `state.json` 中对应模块状态（失败→成功或失败原因更新）

### 3.2 `mfds self-test`

语义：一键执行“只读/无副作用”的验收步骤，帮助你在投入使用前确认环境与脚本健康。

执行步骤（全部为只读或 dry-run）：
1. `mfds help`
2. `mfds doctor`
3. `mfds audit`（会生成 `audit-output/<timestamp>/...`，这是只读导出）
4. `mfds install --dry-run`（预演默认模块；不写 state、不写 zshrc、不安装）

输出：
- 打印每一步 PASS/FAIL
- 最终汇总：
  - PASS：可投入使用（若仍想更谨慎，可先用 custom 安装单模块）
  - FAIL：提示查看哪个日志文件、哪个 audit 目录

## 4. 状态文件设计（state.json v2）

文件路径：`~/.mfds/state.json`

目标：足够支持 resume，同时保持实现简单。

推荐结构（v2）：

```json
{
  "version": 2,
  "updated_at": "2026-04-27T00:00:00Z",
  "last_profile": "custom",
  "last_modules": ["base", "frontend-runtime"],
  "modules": {
    "base": {
      "status": "ok",
      "ts": "2026-04-27T00:00:00Z"
    },
    "frontend-runtime": {
      "status": "failed",
      "ts": "2026-04-27T00:00:00Z",
      "error": "brew bundle failed"
    }
  }
}
```

### 4.1 写入策略（避免 jq 硬依赖）

实现采用“**完全重写 state.json**”的方式（生成一份新的 JSON 覆盖写入），而不是在原 JSON 上做复杂 in-place 编辑。

写入入口建议：
- 每次 `mfds install` 开始时写入：`last_profile` / `last_modules`
- 每个模块完成时写入：`modules.<id>.status/ts/(error)`
- `mfds resume` 重试时同样复用上述写入逻辑

这样实现简单、可预测，且避免 JSON 局部编辑带来的格式问题。

## 5. 模块执行与失败捕获

对每个模块执行：
- 运行 `brew bundle --file <Brewfile>`
- 若失败：捕获退出码，将 `status=failed`，并将错误摘要写入 `error`（例如最后一行或固定字符串）
- 若成功：写入 `status=ok`

## 6. 验收标准（DoD）

1. `mfds resume` 能在存在失败项时重试失败模块；无失败项时正常退出并提示。
2. `mfds self-test` 能跑完四步并给出 PASS/FAIL 汇总。
3. `state.json` 升级为 v2，并能支撑 resume。
4. `mfds install --dry-run` 仍保持“零副作用”。

