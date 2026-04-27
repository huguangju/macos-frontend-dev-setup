#!/usr/bin/env bash
set -euo pipefail

# ==========
# 启用 nvm（Node Version Manager）
# - 写入 ~/.zshrc（幂等：重复执行不会重复追加）
# - 兼容 Apple Silicon(/opt/homebrew) 与 Intel(/usr/local)
# - 仅负责“启用/初始化”，不负责安装 Node 版本
# ==========

ZSHRC="${HOME}/.zshrc"
MARK_BEGIN="# >>> mfds: nvm >>>"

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

# >>> mfds: nvm >>>
# 启用 nvm（Node Version Manager）
export NVM_DIR="$HOME/.nvm"

# 官方安装脚本（~/.nvm/nvm.sh）
if [ -s "$NVM_DIR/nvm.sh" ]; then
  . "$NVM_DIR/nvm.sh"
fi
if [ -s "$NVM_DIR/bash_completion" ]; then
  . "$NVM_DIR/bash_completion"
fi

# Apple Silicon
if [ -s "/opt/homebrew/opt/nvm/nvm.sh" ]; then
  . "/opt/homebrew/opt/nvm/nvm.sh"
fi
if [ -s "/opt/homebrew/opt/nvm/etc/bash_completion.d/nvm" ]; then
  . "/opt/homebrew/opt/nvm/etc/bash_completion.d/nvm"
fi

# Intel
if [ -s "/usr/local/opt/nvm/nvm.sh" ]; then
  . "/usr/local/opt/nvm/nvm.sh"
fi
if [ -s "/usr/local/opt/nvm/etc/bash_completion.d/nvm" ]; then
  . "/usr/local/opt/nvm/etc/bash_completion.d/nvm"
fi
# <<< mfds: nvm <<<
EOF
}

main() {
  ensure_zshrc

  if ! command -v nvm >/dev/null 2>&1; then
    # nvm 命令需要先 source nvm.sh 才会存在，因此这里不把它当成硬性失败
    echo "[INFO] nvm 命令可能尚未在当前 shell 中可用（写入 ~/.zshrc 后重新打开终端即可）" >&2
  fi

  append_block_if_missing
  echo "[INFO] nvm 初始化配置已写入：${ZSHRC}" >&2
  echo "[INFO] 请重新打开终端，或执行：source ~/.zshrc" >&2
}

main "$@"
