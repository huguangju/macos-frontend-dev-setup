#!/usr/bin/env bash
#
# Homebrew 相关工具（bash 3.2 兼容）
# - 注意：该文件用于 source，不应直接执行
# - 依赖：log/die（建议先 source lib/log.sh）
#

[[ -n "${MFDS_LIB_BREW_LOADED:-}" ]] && return 0
MFDS_LIB_BREW_LOADED="1"

ensure_cmd() {
  # 判断命令是否存在
  command -v "$1" >/dev/null 2>&1
}

load_brew_shellenv() {
  # 根据 CPU 架构选择正确的 brew 路径，并在当前进程中加载环境变量
  if [[ -x "/opt/homebrew/bin/brew" ]]; then
    # Apple Silicon
    eval "$(/opt/homebrew/bin/brew shellenv)"
    return 0
  fi
  if [[ -x "/usr/local/bin/brew" ]]; then
    # Intel
    eval "$(/usr/local/bin/brew shellenv)"
    return 0
  fi
  if ensure_cmd brew; then
    eval "$(brew shellenv)"
    return 0
  fi
  return 1
}

bootstrap_macos() {
  # 1) Xcode Command Line Tools
  if ensure_cmd xcode-select; then
    if xcode-select -p >/dev/null 2>&1; then
      log "INFO" "✓ 已检测到 Xcode Command Line Tools"
    else
      log "WARN" "未检测到 Xcode Command Line Tools，尝试触发安装（会弹出系统安装窗口）"
      xcode-select --install >/dev/null 2>&1 || true
      log "WARN" "请在系统弹窗中完成安装后，重新运行 mfds install"
    fi
  else
    log "WARN" "未找到 xcode-select（这在 macOS 上不太正常），将继续尝试后续步骤"
  fi

  # 2) Homebrew
  if ensure_cmd brew; then
    log "INFO" "✓ Homebrew 已安装：$(command -v brew)"
  else
    log "INFO" "未检测到 Homebrew，开始安装（官方脚本）"
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
  fi

  # 3) 为当前脚本加载 brew 环境（避免 brew 安装后仍找不到命令）
  if ! load_brew_shellenv; then
    die "无法加载 Homebrew 环境（未找到 brew 可执行文件）"
  fi
  log "INFO" "✓ brew 可用：$(command -v brew)"
}

ensure_brew_formula() {
  # 确保某个 formula 已安装（幂等）
  local name="$1"
  if brew list --formula "${name}" >/dev/null 2>&1; then
    log "INFO" "✓ brew ${name} 已安装"
    return 0
  fi
  log "INFO" "未检测到 ${name}，开始安装：brew install ${name}"
  brew install "${name}"
}

