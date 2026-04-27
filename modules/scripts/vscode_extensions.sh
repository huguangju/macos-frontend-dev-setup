#!/usr/bin/env bash
set -euo pipefail

# ==========
# 安装 VS Code 扩展（基于扩展 ID 列表文件）
# - 依赖：code 命令可用（VS Code: “Shell Command: Install 'code' command in PATH”）
# - 幂等：已安装的扩展再次安装不会出问题
# ==========

print_help() {
  cat <<'EOF'
用法：
  vscode_extensions.sh <list-file> [list-file...]

说明：
  - list-file：一行一个扩展 ID，例如：dbaeumer.vscode-eslint
  - 支持空行与 # 注释行
EOF
}

ensure_code_cli() {
  if command -v code >/dev/null 2>&1; then
    return 0
  fi

  cat <<'EOF' >&2
[ERROR] 未检测到 `code` 命令，无法自动安装 VS Code 扩展。

请按以下方式启用：
1) 打开 VS Code
2) Cmd+Shift+P
3) 输入并选择：Shell Command: Install 'code' command in PATH
4) 重新打开终端后再运行安装
EOF
  return 1
}

install_from_list() {
  local file="$1"
  if [[ ! -f "${file}" ]]; then
    echo "[WARN] 扩展清单不存在：${file}" >&2
    return 0
  fi

  local line=""
  while IFS= read -r line || [[ -n "${line}" ]]; do
    # 去除首尾空白
    line="$(printf '%s' "${line}" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
    [[ -z "${line}" ]] && continue
    [[ "${line}" == \#* ]] && continue

    echo "[INFO] 安装扩展：${line}" >&2
    # --force 不加：避免反复重装；已安装一般会提示并返回 0
    code --install-extension "${line}" >/dev/null 2>&1 || {
      echo "[WARN] 安装失败：${line}" >&2
    }
  done < "${file}"
}

main() {
  if [[ "${#@}" -lt 1 ]]; then
    print_help
    exit 2
  fi

  ensure_code_cli

  local f
  for f in "$@"; do
    install_from_list "${f}"
  done

  echo "[INFO] VS Code 扩展安装结束" >&2
}

main "$@"

