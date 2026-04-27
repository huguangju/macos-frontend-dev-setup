#!/usr/bin/env bash
set -euo pipefail

# ==========
# 启用 fnm（Fast Node Manager）
# - 写入 ~/.zshrc（幂等：重复执行不会重复追加）
# - 仅负责“启用/初始化”，不负责安装 Node 版本
# ==========

ZSHRC="${HOME}/.zshrc"
MARK_BEGIN="# >>> mfds: fnm >>>"

ensure_zshrc() {
  # 确保 ~/.zshrc 存在
  if [[ ! -f "${ZSHRC}" ]]; then
    touch "${ZSHRC}"
  fi
}

append_block_if_missing() {
  # 仅当标记不存在时才追加（避免重复写入）
  if grep -qF "${MARK_BEGIN}" "${ZSHRC}" 2>/dev/null; then
    return 0
  fi

  cat >> "${ZSHRC}" <<'EOF'

# >>> mfds: fnm >>>
# 启用 fnm（Fast Node Manager）
# 说明：
# - --use-on-cd：进入目录时自动根据 .node-version/.nvmrc 切换版本（若存在）
# - --shell zsh：输出 zsh 兼容的环境变量
if command -v fnm >/dev/null 2>&1; then
  eval "$(fnm env --use-on-cd --shell zsh)"
fi
# <<< mfds: fnm <<<
EOF
}

main() {
  ensure_zshrc

  if ! command -v fnm >/dev/null 2>&1; then
    echo "[WARN] 未检测到 fnm（请先通过 Homebrew 安装：brew install fnm）" >&2
  fi

  append_block_if_missing
  echo "[INFO] fnm 初始化配置已写入：${ZSHRC}" >&2
  echo "[INFO] 请重新打开终端，或执行：source ~/.zshrc" >&2
}

main "$@"
