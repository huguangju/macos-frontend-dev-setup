#!/usr/bin/env bash
#
# clean-config / export-config 相关“净化规则”工具（bash 3.2 兼容）
# - 注意：该文件用于 source，不应直接执行
# - 依赖：
#   - ensure_cmd（建议先 source lib/brew.sh）
#   - trim_ws/log（建议先 source lib/log.sh）
#   - json_get_array/json_get_string（可选：若已 source lib/json.sh 且 python3 可用，会加载 rules.json）
#

[[ -n "${MFDS_LIB_CLEANING_LOADED:-}" ]] && return 0
MFDS_LIB_CLEANING_LOADED="1"

is_ai_vscode_extension() {
  # 将 AI 类扩展归到 optional（默认不强制安装，通常需要登录/订阅）
  # 说明：这里用“白名单 + 轻量通配”策略，避免误伤太多扩展
  local ext="$1"
  case "${ext}" in
    anthropic.claude-code) return 0 ;;
    github.copilot|github.copilot-chat|github.copilot-labs|github.copilot-nightly) return 0 ;;
    github.copilot-*) return 0 ;;
    *) return 1 ;;
  esac
}

clean_rules__in_array() {
  # $1: needle, $@: haystack
  local needle="$1"; shift || true
  local x
  for x in "$@"; do
    [[ "${x}" == "${needle}" ]] && return 0
  done
  return 1
}

clean_rules__is_ai_vscode_extension() {
  # 基于规则文件中的“shell pattern”列表判断（例如 github.copilot-*）
  # 依赖全局数组：MFDS_CLEAN_RULE_AI_VSCODE_PATTERNS
  local ext="$1"
  local pat
  for pat in "${MFDS_CLEAN_RULE_AI_VSCODE_PATTERNS[@]}"; do
    # 注意：这里不能给 ${pat} 加引号，否则通配符会失效
    # shellcheck disable=SC2053
    if [[ "${ext}" == ${pat} ]]; then
      return 0
    fi
  done
  return 1
}

mfds_clean_rules__reset_defaults() {
  # 内置最小规则：必须保持与历史版本一致
  MFDS_CLEAN_RULE_KNOWN_BAD_CASKS=(
    "docker-desktop"
  )
  MFDS_CLEAN_RULE_DUP_QUICKLOOK_PREFER="qlvideo"
  MFDS_CLEAN_RULE_DUP_QUICKLOOK_REMOVE=(
    "quicklook-video"
  )
  MFDS_CLEAN_RULE_AI_VSCODE_PATTERNS=(
    "anthropic.claude-code"
    "github.copilot"
    "github.copilot-chat"
    "github.copilot-labs"
    "github.copilot-nightly"
    "github.copilot-*"
  )
}

mfds_clean_rules_init() {
  # 尝试从 rules.json 读取规则；失败则使用内置最小规则
  # 用法：mfds_clean_rules_init <rules_file>
  local rules_file="$1"

  mfds_clean_rules__reset_defaults

  # 仅在 python3 可用且 json_get_* 存在时尝试解析
  if ! ensure_cmd python3; then
    return 0
  fi
  if [[ ! -f "${rules_file}" ]]; then
    return 0
  fi
  if ! declare -F json_get_array >/dev/null 2>&1; then
    return 0
  fi
  if ! declare -F json_get_string >/dev/null 2>&1; then
    return 0
  fi

  local rules_ok="true"
  local _tmp _line
  local tmp_known_bad=()
  local tmp_dup_prefer=""
  local tmp_dup_remove=()
  local tmp_ai_patterns=()

  if _tmp="$(json_get_array "${rules_file}" "known_bad_casks" 2>/dev/null)"; then
    while IFS= read -r _line; do
      _line="$(trim_ws "${_line}")"
      [[ -z "${_line}" ]] && continue
      tmp_known_bad+=("${_line}")
    done <<< "${_tmp}"
  else
    rules_ok="false"
  fi

  if _tmp="$(json_get_string "${rules_file}" "duplicate_cask_groups.quicklook.prefer" 2>/dev/null)"; then
    _tmp="$(trim_ws "${_tmp}")"
    [[ -n "${_tmp}" ]] || rules_ok="false"
    tmp_dup_prefer="${_tmp}"
  else
    rules_ok="false"
  fi

  if _tmp="$(json_get_array "${rules_file}" "duplicate_cask_groups.quicklook.remove" 2>/dev/null)"; then
    while IFS= read -r _line; do
      _line="$(trim_ws "${_line}")"
      [[ -z "${_line}" ]] && continue
      tmp_dup_remove+=("${_line}")
    done <<< "${_tmp}"
  else
    rules_ok="false"
  fi

  if _tmp="$(json_get_array "${rules_file}" "ai_vscode_extensions" 2>/dev/null)"; then
    while IFS= read -r _line; do
      _line="$(trim_ws "${_line}")"
      [[ -z "${_line}" ]] && continue
      tmp_ai_patterns+=("${_line}")
    done <<< "${_tmp}"
  else
    rules_ok="false"
  fi

  if [[ "${rules_ok}" == "true" ]]; then
    MFDS_CLEAN_RULE_KNOWN_BAD_CASKS=("${tmp_known_bad[@]}")
    MFDS_CLEAN_RULE_DUP_QUICKLOOK_PREFER="${tmp_dup_prefer}"
    MFDS_CLEAN_RULE_DUP_QUICKLOOK_REMOVE=("${tmp_dup_remove[@]}")
    MFDS_CLEAN_RULE_AI_VSCODE_PATTERNS=("${tmp_ai_patterns[@]}")
    return 0
  fi

  log "WARN" "clean-config：规则文件解析失败，已回退到内置最小规则（文件：${rules_file}）"
  return 0
}

# 载入时先初始化一份默认规则，避免在 set -u 下引用未定义数组
mfds_clean_rules__reset_defaults
