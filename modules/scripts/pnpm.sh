#!/usr/bin/env bash
set -euo pipefail

# ==========
# 启用 pnpm
# - 推荐方式：使用 Node 自带的 corepack 来启用/激活 pnpm
# - 写入 ~/.zshrc（幂等）：可选地加入 PNPM_HOME 到 PATH（便于 pnpm setup 场景）
# ==========

ZSHRC="${HOME}/.zshrc"
MARK_BEGIN="# >>> mfds: pnpm >>>"

ensure_zshrc() {
  if [[ ! -f "${ZSHRC}" ]]; then
    touch "${ZSHRC}"
  fi
}

append_block_if_missing() {
  if grep -qF "${MARK_BEGIN}" "${ZSHRC}" 2>/dev/null; then
    return 0
  fi

  cat >> "${ZSHRC}" <<'EOF'

# >>> mfds: pnpm >>>
# pnpm 的可选 PATH 配置（主要用于 pnpm setup 生成的 bin 目录）
export PNPM_HOME="$HOME/Library/pnpm"
case ":$PATH:" in
  *":$PNPM_HOME:"*) ;;
  *) export PATH="$PNPM_HOME:$PATH" ;;
esac
# <<< mfds: pnpm <<<
EOF
}

enable_pnpm_with_corepack() {
  if ! command -v node >/dev/null 2>&1; then
    echo "[WARN] 未检测到 node：请先通过 fnm/nvm 安装并启用一个 Node 版本后再运行本脚本" >&2
    return 0
  fi

  if ! command -v corepack >/dev/null 2>&1; then
    echo "[WARN] 未检测到 corepack（你的 Node 版本可能过旧）。建议升级到 Node 16+ / 18+。" >&2
    return 0
  fi

  # corepack enable：启用包管理器代理（会创建 shim）
  corepack enable >/dev/null 2>&1 || true

  # 激活 pnpm（尽量使用最新版本；重复执行通常是幂等的）
  corepack prepare pnpm@latest --activate >/dev/null 2>&1 || true

  if command -v pnpm >/dev/null 2>&1; then
    echo "[INFO] pnpm 已可用：$(pnpm -v)" >&2
  else
    echo "[WARN] pnpm 仍不可用：请确认当前 shell 已加载 Node 环境（重新打开终端或 source ~/.zshrc）" >&2
  fi
}

main() {
  ensure_zshrc
  append_block_if_missing
  enable_pnpm_with_corepack
  echo "[INFO] pnpm 配置完成（如需生效，请重新打开终端或 source ~/.zshrc）" >&2
}

main "$@"
