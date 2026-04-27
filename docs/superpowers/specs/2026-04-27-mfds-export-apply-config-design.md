# mfds：export-config / apply-config（单文件迁移配置）设计

日期：2026-04-27  
适用项目：macos-frontend-dev-setup（mfds）  
目标：旧机导出单文件配置，新机导入后尽可能复刻旧机开发环境（软件 + 常见配置）  

## 1. 背景

当前项目已经具备：
- `mfds audit`：导出 `audit-output/<timestamp>/`（Brewfile、report.md/json、VS Code 扩展等）
- `mfds install`：按模块安装（brew + 脚本化配置）

痛点：新旧机器差异对比需要人工查看 `audit-output/<timestamp>/`，迁移流程不够“傻瓜化”。

## 2. 目标与非目标

### 2.1 目标（用户已确认：尽可能完整）

1. 旧机器执行一次命令，生成**一份单文件配置**（JSON）：
   - 尽可能覆盖“可复现安装”的清单（brew taps/formulae/casks）
   - 覆盖 VS Code 扩展清单
   - 覆盖 Node 版本管理器偏好（fnm 默认、nvm 可选）与 pnpm/corepack 策略
   - 覆盖 `/Applications` 清单作为参考（不保证都可自动安装）
2. 新机器导入该单文件后，执行“自动复刻”：
   - 自动安装可复现项（brew + VS Code 扩展 + Node/pnpm）
   - 对不可复现项生成“缺失清单/手动安装建议”
3. 全流程不要求用户手动对比目录，也不要求用户手动挑选大量文件。

### 2.2 非目标

- 不导出/导入敏感信息（Keychain、token、私钥、登录态等）
- 不保证 100% GUI App 都能自动安装（以 Homebrew cask/mas 为可复现来源；其余仅参考）
- 不引入重依赖（jq 不是硬依赖；优先用 python3 或稳定格式输出）

### 2.3 需要用户手动备份/复制的配置（提醒项）

单文件配置（export-config）只覆盖“可复现安装清单 + 常见工具扩展/策略”。对于**个性化配置**与**敏感信息**，仍建议你在旧机器上手动备份或复制到新机器（mfds 不会自动打包这些内容）。

#### 强烈建议备份（迁移必需）

1. SSH：`~/.ssh/`（至少 `id_*`、`config`、`known_hosts`）
2. Git 身份与全局配置：
   - `~/.gitconfig`
   - `~/.gitignore_global`（若有）
3. 终端/Shell 配置（按你实际使用的 shell 选择）：
   - `~/.zshrc`、`~/.zprofile`（常见）
   - `~/.bashrc`、`~/.bash_profile`（若用 bash）
   - `~/.oh-my-zsh/`（若使用 oh-my-zsh）
4. VS Code 用户配置（扩展可自动装，但配置需备份）：
   - `~/Library/Application Support/Code/User/`（settings/keybindings/snippets 等）

#### 建议备份（省大量时间）

1. 包管理器/私有源配置（可能包含 token，请自行甄别与脱敏）：
   - `~/.npmrc`
   - `~/.pnpmrc` / `~/.config/pnpm/`（若有）
   - `.yarnrc.yml`（若使用 Yarn）
2. GPG（若你对 commit 做签名）：`~/.gnupg/`
3. 常用 CLI 工具配置（按需）：
   - `~/.config/` 下你常用工具的配置目录（例如 `gh`、`starship` 等）

#### 可选（看你用不用）

1. Docker Desktop：建议通过官方方式导出/迁移数据（不建议直接拷贝内部数据目录）
2. JetBrains/Cursor 等 IDE：优先使用各自的“同步/导出设置”功能（通常比手动拷贝更稳）

## 3. 命令设计

### 3.1 `mfds export-config`

旧机执行：

```bash
./bin/mfds export-config
```

输出：在仓库根目录（或用户指定路径）生成单文件：
- `mfds-config-<hostname>-<timestamp>.json`

可选参数：
- `--out <path>`：指定输出文件路径
- `--include-applications true|false`：是否包含 `/Applications` 参考清单（默认 true）
- `--clean`：同时输出 raw + cleaned 两份配置（默认同时输出；见 4.3）

### 3.2 `mfds apply-config`

新机执行：

```bash
./bin/mfds apply-config --file /path/to/mfds-config.json
```

可选参数：
- `--dry-run`：仅预演将执行哪些步骤（不安装、不改系统、不写 zshrc）
- `--skip-vscode-extensions`：跳过扩展安装
- `--skip-node`：跳过 Node/pnpm 配置
- `--skip-casks` / `--skip-formulae`：跳过某类 brew 安装

行为：
1) `bootstrap`（Xcode CLT + brew）  
2) 安装 brew taps/formulae/casks（尽量幂等）  
3) Node 版本管理器：按配置选择 fnm/nvm（默认推荐 fnm）  
4) pnpm：按 corepack 启用/激活  
5) VS Code 扩展：安装扩展清单（AI 扩展默认可选）  
6) /Applications：输出“新机缺失但不可复现”的参考清单（生成 `manual.md`）  

## 4. 配置文件格式（JSON schema v1）

文件约定：UTF-8、JSON、顶层包含 `schema_version`。

```json
{
  "schema_version": 1,
  "meta": {
    "generated_at": "2026-04-27T00:00:00Z",
    "hostname": "hugodeMac-mini",
    "os": "Darwin ...",
    "mfds_version": "0.1.0"
  },
  "brew": {
    "taps": ["homebrew/cask", "homebrew/core"],
    "formulae": ["git", "ripgrep", "jq"],
    "casks": ["google-chrome", "visual-studio-code"]
  },
  "node": {
    "preferred_manager": "fnm",
    "allow_nvm": true,
    "pnpm": {
      "enable_corepack": true
    }
  },
  "vscode": {
    "extensions": {
      "recommended": ["dbaeumer.vscode-eslint", "esbenp.prettier-vscode"],
      "optional": ["github.copilot-chat", "anthropic.claude-code"]
    }
  },
  "applications": {
    "enabled": true,
    "items": [
      "WeChat.app",
      "Notion.app"
    ]
  }
}
```

### 4.1 生成规则（export-config）

数据来源优先级：
- brew：
  - taps：`brew tap`
  - formulae：`brew list --formula`
  - casks：`brew list --cask`
- vscode：
  - 若 `code` 存在：`code --list-extensions`
  - 将已知 AI 类扩展（如 `github.copilot-chat` / `anthropic.claude-code`）默认归到 `optional`
  - 其余归到 `recommended`
- node：
  - 若检测到 `~/.nvm/` 则默认 `preferred_manager=nvm`，否则默认 `fnm`
  - `enable_corepack=true`
- applications：
  - macOS 扫描 `/Applications` 与 `/Applications/Utilities`，生成 items（仅参考）

### 4.3 导出即净化（export-config --clean）

用户希望在导出阶段就生成“可迁移/可复刻”的净化版配置，避免后续手动清理。

当执行：

```bash
./bin/mfds export-config --clean
```

默认行为：

1) 同时输出两份配置文件：
- `mfds-config-<hostname>-<timestamp>.raw.json`：原始全量导出（便于回溯/排查）
- `mfds-config-<hostname>-<timestamp>.cleaned.json`：净化后导出（推荐新机 apply）

2) 若用户指定 `--out <path>`，则把 `<path>` 视为“基名”，自动派生：
- `<base>.raw.json`
- `<base>.cleaned.json`

净化规则（cleaned.json）：

- brew.formulae：
  - 默认使用 `brew leaves`（仅顶层 formulae），降低“依赖噪音”与迁移成本
  - raw 仍使用 `brew list --formula`
- brew.casks：
  - 移除已知问题/冲突项：`docker-desktop`
  - QuickLook 视频预览类去重：默认保留 `qlvideo`，移除 `quicklook-video`（若存在）
  - 其余保持不动，避免过度替用户做决策
- vscode.extensions：
  - AI 类扩展（例如 `github.copilot*` / `anthropic.claude-code`）默认归入 `optional`
  - 其余归入 `recommended`（保持“偏完整”）

CLI 输出：
- 打印 raw 与 cleaned 的路径
- 提示新机优先使用 cleaned 执行 `apply-config`

### 4.2 应用规则（apply-config）

- 安装顺序：
  1) taps → formulae → casks
  2) Node manager（fnm/nvm）→ 写入 `~/.zshrc` 标记块 → pnpm（corepack）
  3) VS Code 扩展
- 幂等：
  - brew：已安装则跳过（或提示 up-to-date）
  - 扩展：已安装再安装通常无害
  - zshrc：用 `# >>> mfds: ... >>>` 块幂等追加
- 输出产物：
  - 日志：`~/.mfds/logs/<timestamp>.log`
  - 状态：沿用 `~/.mfds/state.json` v2（标记 apply-config 的执行结果）
  - 手动清单：在仓库根目录生成 `mfds-manual-<timestamp>.md`（列出无法自动复现的 /Applications 项）

## 5. 安全与隐私

- export-config 不导出任何凭据：
  - 不读取 Keychain
  - 不读取 npm token / registry auth
  - 不读取 SSH 私钥
- apply-config 不会自动登录任何软件/账号

## 6. 验收标准（DoD）

1. 旧机执行 `mfds export-config` 能生成 1 个 JSON 文件（可携带、可提交到 git）。
2. 新机执行 `mfds apply-config --file <json>` 能安装 brew 项、配置 Node/pnpm、安装 VS Code 扩展。
3. `/Applications` 项会被写入手动清单 `mfds-manual-<timestamp>.md`，且不会阻塞自动安装流程。
4. `--dry-run` 可用：不安装、不写 zshrc、不写 state，仅输出计划执行内容。
