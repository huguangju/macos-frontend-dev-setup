# macos-frontend-dev-setup（前端工作流向）设计稿

日期：2026-04-26  
状态：已与用户确认（进入实现前的最终设计稿）  

## 1. 背景与目标

用户需要在**全新 Mac**上快速搭建前端开发环境，并希望：

1. 能**盘点当前 Mac 已安装的软件/工具并分类**，导出结构化清单；
2. 在新电脑上支持**全量安装 / 部分安装 / 渐进式安装（可恢复进度）**；
3. 系统保持**通用、可扩展**，但**不要过度复杂/过重**；
4. 安装方式尽量采用**官方/主流推荐**；
5. 为后续可能引入 **Tauri UI** 预留接口，但不把当前方案做成“重应用”。

本项目对外名称为 **macos-frontend-dev-setup**；主入口命令为 **mfds**。本设计以“**前端工作流**”为第一优先级组织模块与输出。

## 2. 非目标（明确不做什么）

- 不直接读取用户电脑系统清单（通过用户在本机运行 audit 脚本导出）。
- 不采集隐私信息：不读取 Keychain、不导出 token、不过度打包配置文件内容。
- 不强制做成 GUI；Tauri 仅作为未来可选演进方向。
- 不追求“全量系统扫描”的极致覆盖（避免噪音与维护成本），以**可复现**与**前端工作流有效**为主。

## 3. 总体方案概览

采用“**轻量核心 + 可插拔模块（Brewfile 驱动）**”的结构：

- 核心脚本负责：
  - 交互式菜单（默认入口）
  - 模块选择（全量/自定义/渐进恢复）
  - 执行、日志、状态记录（可恢复）
  - 统一的检查/幂等策略
- 模块负责：
  - 描述信息（名称/分类/依赖/默认勾选）
  - 软件清单（优先 Brewfile）
  - 少量必要脚本（如 fnm 初始化写入 shell 配置）
- 审计（audit）负责：
  - 导出 Brewfile + 补齐信息（/Applications、VS Code 扩展等）
  - 以“前端工作流”分类输出 report.md / report.json
  - 为后续自动更新模块提供结构化输入

## 4. 项目命名与目录结构（拟）

### 4.1 命名约定

- 项目名：`macos-frontend-dev-setup`
- 主入口命令：`mfds`（位于 `bin/mfds`）
- `init.sh`：**不保留兼容入口**（用户已确认）

### 4.2 目录结构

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
  audit/
    audit.sh
    categories.json
  docs/
    superpowers/specs/
      2026-04-26-macos-frontend-dev-setup-design.md
    brand.webp
  README.md
  README.en.md
  LICENSE
```

## 5. 模块与分类（前端工作流优先）

### 5.1 分类（菜单展示顺序）

1. **基础与系统依赖**
   - Xcode Command Line Tools
   - Homebrew
   -（可选）常用 macOS 开发向设置
2. **终端与 Shell 体验**
   - iTerm2（或系统终端保持可选）
   - 常用 CLI（rg/fd/bat/fzf/jq/gh…）
3. **IDE / 编辑器 / AI 工具**
   - VS Code（支持扩展导出/安装）
   - Cursor
   - Codex / Trae / Claude Code（尽量走 cask；否则输出“官方安装指引 + 安装检测”）
4. **Node.js 与包管理（前端核心）**
   - fnm（默认）
   - nvm（可选）
   - Node LTS（默认安装并设为 default）
   - pnpm（用户已选；按官方/主流推荐方式启用）
5. **浏览器与调试**
   - Chrome（默认）
   - Firefox（可选）
6. **API / 抓包 / 网络调试**
   - Postman / Apifox（策略：可选其一或都装；默认提供推荐组合）
   - Charles / Proxyman（可选）
7. **容器与本地服务**
   - Docker Desktop（用户已选）
   -（可选）少量本地服务（默认不重）
8. **效率工具（可选）**
   - Rectangle、Alfred 等

### 5.2 默认安装档案（profiles）

- `frontend-min`：基础 + 终端 + VS Code + fnm/Node + pnpm + Chrome
- `frontend-full`：在 min 基础上增加 Cursor/AI + API/抓包 + Docker + 常用效率工具

## 6. 安装模式与用户体验

### 6.1 交互式菜单（默认入口）

`./bin/mfds install`：

1. 选择安装模式：
   - 全量安装（默认勾选推荐模块）
   - 自定义安装（按分类勾选模块）
   - 渐进式安装（读取上次 state，继续未完成模块）
2. 执行并显示进度与结果汇总

### 6.2 渐进式与可恢复

- 状态文件：`~/.macdevkit/state.json`（实现阶段可更名为 `~/.mfds/`，以最终实现为准）
- 日志：`~/.macdevkit/logs/<timestamp>.log`

### 6.3 幂等策略

- 对 brew：优先 `brew bundle --file <Brewfile>`（可复现、可多次运行）
- 对脚本化步骤：先检测后执行（例如 fnm 是否已初始化）
- 对 GUI 应用：检测 /Applications 或 brew cask 状态，避免重复安装提示

## 7. “官方/主流推荐”的安装策略（关键决策）

- Xcode CLT：`xcode-select --install`（并提示用户等待安装完成）
- Homebrew：Homebrew 官方安装脚本
- 应用安装：优先 `brew install --cask`
- MAS：可选（检测 `mas` 存在才导出/安装）
- Node 体系：
  - 版本管理器策略：**fnm 默认 + nvm 可选**
    - fnm：通过 Homebrew 安装；优点是轻量、安装快、对 shell 配置侵入更小
    - nvm：生态更成熟，适配资料/脚本更多；但 shell 初始化相对更“重”
    - 实现方式：将“Node 版本管理器”设计为可切换模块/选项，避免未来锁死在单一方案
  - Node：默认安装 LTS，并设为 default（由所选版本管理器完成）
  - pnpm：默认采用官方/主流推荐方式启用（实现阶段会固定默认策略，并可扩展为可切换）
- Docker：Docker Desktop（官方推荐）

## 8. 审计（audit）：盘点与分类输出

### 8.1 运行方式

- `./bin/mfds audit` 或 `audit/audit.sh`（只读，不做安装/卸载）

### 8.2 输出目录与文件（用户确认：尽量全量）

生成：`audit-output/<timestamp>/`

必含：
- `Brewfile`（`brew bundle dump`）
- `report.md`（按前端工作流分类 + 未分类区）
- `report.json`（结构化数据）

尽量包含（检测到才生成）：
- `brew-formulae.txt`、`brew-casks.txt`
- `mas-list.txt`（如可用）
- `applications.txt`（扫描 `/Applications`，补齐非 brew 安装项）
- `vscode-extensions.txt`（如可用）
- `node.txt` / `fnm.txt`
- `pnpm-globals.txt`（如可用）

### 8.3 分类机制（轻量可扩展）

- `audit/categories.json`：维护“名称/包名 → 分类”映射
- 识别不了的统一归到“未分类”，在 `report.md` 中突出提示，便于用户补映射

### 8.4 基于审计结果更新安装清单（工作流）

推荐工作流：

1. 用户在“旧电脑”运行 `mfds audit`，得到 `audit-output/<timestamp>/report.json`
2. 维护者根据 `report.json`：
   - 将已存在且可复现的项归入对应模块 Brewfile（cask/formula/mas）
   - 对“非 brew 安装”的应用：
     - 若存在可靠的 brew cask/mas，则补齐为可复现安装
     - 否则写入 `modules/manual.md`（或同类文档），给出**官方安装方式链接 + 安装检测方式**
3. 在“新电脑”执行 `mfds install`，选择全量/自定义/渐进式安装

## 9. 与现有代码的关系（演进）

仓库当前包含（重构前）：
- `init.sh`（较长的交互式安装脚本，后续将移除）
- `macdevkit-cli/`（Rust CLI wrapper，**无需保留**，用户已确认）

演进策略：
- 第一阶段（本次）：以 bash “轻量核心 + 模块化”落地为主，确保功能完整、可维护；入口为 `bin/mfds`。
- 不保留 Rust CLI：后续实现将直接移除 `macdevkit-cli/`，避免维护两套入口。
- Tauri UI（未来）：只需要调用 `mfds` 并读取 `modules.json` / `state.json` / `report.json`，无需重写安装逻辑。

## 10. 安全与隐私边界

- 审计脚本只导出“清单/版本/存在性”，不读取敏感配置内容。
- 明确不读取：Keychain、SSH 私钥、npm token、私有仓库凭据等。

## 11. 验收标准（Definition of Done）

1. `mfds install` 可交互选择模块，并支持“全量/自定义/渐进式继续”。
2. `mfds audit` 能生成 `Brewfile + report.md + report.json`，并按前端工作流分类。
3. 模块可扩展：新增一个 Brewfile/模块配置即可出现在菜单中。
4. 重复执行安全：不会导致明显重复安装与错误配置堆叠。
5. 文档清晰：README 增加“推荐工作流：先 audit 再 install / update”。
