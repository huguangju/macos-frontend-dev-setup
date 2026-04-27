#!/usr/bin/env bash
#
# 通用日志/交互工具（bash 3.2 兼容）
# - 注意：该文件用于 source，不应直接执行
#

[[ -n "${MFDS_LIB_LOG_LOADED:-}" ]] && return 0
MFDS_LIB_LOG_LOADED="1"

log() {
  # 中文日志，便于用户理解；同时写入日志文件
  # 用法：log <LEVEL> <message...>
  local level="$1"; shift
  local msg
  msg=$(printf '[%s] %s\n' "${level}" "$*")
  # tee：既输出到 stderr，也追加到当前日志文件（若尚未初始化，则写到 /dev/null）
  printf '%s' "${msg}" | tee -a "${MFDS_CURRENT_LOG:-/dev/null}" >&2 || true
}

die() {
  log "ERROR" "$*"
  exit 1
}

prompt() {
  # 读取用户输入（支持默认值）
  local msg="$1"
  local default="${2:-}"
  local ans=""

  if [[ -n "${default}" ]]; then
    read -r -p "${msg} [默认：${default}] " ans || true
    if [[ -z "${ans}" ]]; then ans="${default}"; fi
  else
    read -r -p "${msg} " ans || true
  fi
  printf '%s' "${ans}"
}

trim_ws() {
  # 去除首尾空白（用于解析命令输出）
  # shellcheck disable=SC2001
  printf '%s' "$1" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//'
}

