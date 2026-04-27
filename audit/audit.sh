#!/usr/bin/env bash
set -euo pipefail

# ==========
# audit：系统盘点与报告导出（只读）
# ==========
#
# 目标：
# - 在仓库根目录生成：audit-output/<timestamp>/
# - 仅做只读导出，不修改系统配置
#
# 输出文件（尽量可选、可降级）：
# - Brewfile（brew bundle dump --force）
# - brew-formulae.txt
# - brew-casks.txt
# - mas-list.txt（若 mas 存在）
# - applications.txt
# - vscode-extensions.txt（若 code 存在）
# - node.txt（paths/versions）
# - pnpm-globals.txt（若 pnpm 存在）
# - report.json（无需 jq/python）
# - report.md（含“前端工作流”分类）

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "${script_dir}/.." && pwd)"

ts="$(date +%Y%m%d-%H%M%S)"
out_root="${repo_root}/audit-output"
out_dir="${out_root}/${ts}"

mkdir -p "${out_dir}"

notes_file="${out_dir}/notes.txt"
touch "${notes_file}"

note() {
  # 记录降级/缺失信息（同时写入 stdout，便于 CLI 反馈）
  printf '%s\n' "$*" | tee -a "${notes_file}" >/dev/null
}

have_cmd() { command -v "$1" >/dev/null 2>&1; }

json_escape() {
  # 仅满足本脚本输出需求的最小转义（避免引入 jq/python）
  # shellcheck disable=SC2001
  local s="${1:-}"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  s="${s//$'\n'/\\n}"
  s="${s//$'\r'/\\r}"
  s="${s//$'\t'/\\t}"
  printf '%s' "${s}"
}

write_text_or_note() {
  local path="$1"; shift
  local msg="$1"; shift
  printf '%s\n' "${msg}" > "${path}"
  note "${msg}"
}

try_run_to_file() {
  # 运行命令，将 stdout+stderr 写入文件；失败不退出，只记录 note
  local path="$1"; shift
  local display="$1"; shift
  {
    "$@" 2>&1
  } > "${path}" || {
    write_text_or_note "${path}" "未能执行：${display}"
    return 1
  }
  return 0
}

count_lines() {
  local f="$1"
  if [[ -f "${f}" ]]; then
    wc -l < "${f}" 2>/dev/null | tr -d ' ' || echo "0"
  else
    echo "0"
  fi
}

category_of() {
  # 轻量级分类（避免关联数组，兼容 macOS Bash 3.2）
  # 输入：brew formula/cask 名称
  # 输出：IDE/终端/前端核心/调试/网络/容器/效率/未分类
  local name="${1:-}"
  case "${name}" in
    # IDE / 编辑器 / AI
    visual-studio-code|vscode|zed|sublime-text|neovim|vim|idea|intellij-idea|webstorm|pycharm|goland|rubymine|clion|fleet|cursor|warp)
      echo "IDE" ;;

    # 终端 / Shell / 常用 CLI
    iterm2|kitty|alacritty|wezterm|tmux|zsh|fish|bash|starship|oh-my-posh|fzf|ripgrep|fd|bat|eza|htop|btop|direnv|jq|gh|shellcheck|cloc|tldr|tree|z.lua|wget)
      echo "终端" ;;

    # 前端核心（Node/包管理/构建）
    node|nodejs|fnm|nvm|volta|corepack|npm|pnpm|yarn|bun|deno|watchman|esbuild|vite|webpack|rollup|typescript)
      echo "前端核心" ;;

    # 调试（浏览器/抓日志/性能）
    google-chrome|chromium|firefox|microsoft-edge|safari-technology-preview|playwright|selenium-server|ngrok|charles|proxyman|dash|electron-fiddle)
      echo "调试" ;;

    # 网络（API/抓包/DNS/Hosts）
    curl|wget|httpie|grpcurl|mitmproxy|wireshark|tcpdump|nmap|dnsmasq|openssl|apifox|postman|switchhosts)
      echo "网络" ;;

    # 容器 / 本地服务
    docker|docker-desktop|docker-compose|colima|podman|kubernetes-cli|kubectl|kind|minikube|helm|k9s|lima|orbstack)
      echo "容器" ;;

    # 效率工具 / 沟通 / 预览增强
    raycast|alfred|rectangle|karabiner-elements|the-unarchiver|1password|notion|obsidian|slack|telegram|discord|zoom|figma|wechat|wechatwork|dingtalk|feishu|tencent-meeting|qq|localsend|tencent-lemon|applite|qlcolorcode|qlmarkdown|quicklook-json|qlvideo|suspicious-package|skim|iina|eudic|yuque|wpsoffice)
      echo "效率" ;;

    *)
      echo "未分类" ;;
  esac
}

append_line() {
  # append_line VAR_NAME "text"
  local var="$1"
  local line="$2"
  local cur="${!var:-}"
  if [[ -z "${cur}" ]]; then
    printf -v "${var}" '%s' "${line}"
  else
    printf -v "${var}" '%s\n%s' "${cur}" "${line}"
  fi
}

write_category_section() {
  # write_category_section "标题" "内容(多行)" >> report.md
  local title="$1"
  local body="${2:-}"
  printf '### %s\n\n' "${title}"
  if [[ -z "${body}" ]]; then
    printf '_（无）_\n\n'
    return 0
  fi
  local line
  while IFS= read -r line; do
    [[ -z "${line}" ]] && continue
    printf -- '- %s\n' "${line}"
  done <<< "${body}"
  printf '\n'
}

note "开始导出审计信息：audit-output/${ts}"
note "提示：本脚本只读，不会修改你的系统。"

# ----------
# Brew（可选）
# ----------
brew_available="false"
if have_cmd brew; then
  brew_available="true"

  # Brewfile
  if ! try_run_to_file "${out_dir}/Brewfile" "brew bundle dump" \
    brew bundle dump --force --file "${out_dir}/Brewfile"; then
    note "brew bundle dump 不可用（可能未安装 brew-bundle，或当前环境不支持）。"
  fi

  # formulae / casks
  if ! try_run_to_file "${out_dir}/brew-formulae.txt" "brew list --formula" \
    brew list --formula; then
    note "无法导出 brew formula 列表。"
  fi

  if ! try_run_to_file "${out_dir}/brew-casks.txt" "brew list --cask" \
    brew list --cask; then
    note "无法导出 brew cask 列表。"
  fi
else
  write_text_or_note "${out_dir}/Brewfile" "未检测到 brew：无法导出 Brewfile（brew bundle dump）。"
  write_text_or_note "${out_dir}/brew-formulae.txt" "未检测到 brew：无法导出 brew formula 列表。"
  write_text_or_note "${out_dir}/brew-casks.txt" "未检测到 brew：无法导出 brew cask 列表。"
fi

# ----------
# mas（可选）
# ----------
mas_available="false"
if have_cmd mas; then
  mas_available="true"
  if ! try_run_to_file "${out_dir}/mas-list.txt" "mas list" mas list; then
    note "mas list 执行失败。"
  fi
else
  write_text_or_note "${out_dir}/mas-list.txt" "未检测到 mas：跳过 Mac App Store 已购应用导出。"
fi

# ----------
# /Applications（可选）
# ----------
if [[ "$(uname -s)" == "Darwin" ]]; then
  {
    echo "### /Applications"
    ls -1 /Applications 2>&1 || true
    echo
    echo "### /Applications/Utilities"
    ls -1 "/Applications/Utilities" 2>&1 || true
  } > "${out_dir}/applications.txt"
else
  write_text_or_note "${out_dir}/applications.txt" "当前系统非 macOS（Darwin）：跳过 /Applications 列表导出。"
fi

# ----------
# VS Code 扩展（可选）
# ----------
vscode_available="false"
if have_cmd code; then
  vscode_available="true"
  if ! try_run_to_file "${out_dir}/vscode-extensions.txt" "code --list-extensions" \
    code --list-extensions; then
    note "code --list-extensions 执行失败（可能未安装 VS Code CLI 或未配置 PATH）。"
  fi
else
  write_text_or_note "${out_dir}/vscode-extensions.txt" "未检测到 code：跳过 VS Code 扩展导出。"
fi

# ----------
# Node / 包管理信息
# ----------
{
  echo "# Node / 包管理（paths & versions）"
  echo
  echo "## 环境"
  echo "uname: $(uname -a 2>/dev/null || true)"
  echo "date: $(date 2>/dev/null || true)"
  echo

  echo "## 可执行文件路径"
  for c in node npm npx corepack pnpm yarn bun deno fnm nvm volta; do
    if have_cmd "${c}"; then
      echo "${c}: $(command -v "${c}")"
    else
      echo "${c}: (not found)"
    fi
  done
  echo

  echo "## 版本管理器（更可靠的检测）"
  if [[ -s "${HOME}/.nvm/nvm.sh" ]]; then
    echo "nvm_install: ${HOME}/.nvm (detected)"
    echo "nvm_sh: ${HOME}/.nvm/nvm.sh"
  elif [[ -s "/opt/homebrew/opt/nvm/nvm.sh" ]]; then
    echo "nvm_install: /opt/homebrew (detected)"
    echo "nvm_sh: /opt/homebrew/opt/nvm/nvm.sh"
  elif [[ -s "/usr/local/opt/nvm/nvm.sh" ]]; then
    echo "nvm_install: /usr/local (detected)"
    echo "nvm_sh: /usr/local/opt/nvm/nvm.sh"
  else
    echo "nvm_install: (not detected)"
  fi
  if [[ -d "${HOME}/.fnm" ]]; then
    echo "fnm_dir: ${HOME}/.fnm (detected)"
  fi
  echo

  echo "## 版本"
  if have_cmd node; then echo "node -v: $(node -v 2>/dev/null || true)"; fi
  if have_cmd npm; then echo "npm -v: $(npm -v 2>/dev/null || true)"; fi
  if have_cmd corepack; then echo "corepack --version: $(corepack --version 2>/dev/null || true)"; fi
  if have_cmd pnpm; then echo "pnpm -v: $(pnpm -v 2>/dev/null || true)"; fi
  if have_cmd yarn; then echo "yarn -v: $(yarn -v 2>/dev/null || true)"; fi
  if have_cmd bun; then echo "bun -v: $(bun -v 2>/dev/null || true)"; fi
  if have_cmd deno; then echo "deno --version: $(deno --version 2>/dev/null | head -n 1 || true)"; fi
  if have_cmd fnm; then echo "fnm --version: $(fnm --version 2>/dev/null || true)"; fi
  if have_cmd volta; then echo "volta --version: $(volta --version 2>/dev/null || true)"; fi
} > "${out_dir}/node.txt"

# ----------
# pnpm 全局包（可选）
# ----------
pnpm_available="false"
if have_cmd pnpm; then
  pnpm_available="true"
  {
    echo "# pnpm 全局包"
    echo
    echo "pnpm: $(command -v pnpm)"
    echo "pnpm -v: $(pnpm -v 2>/dev/null || true)"
    echo
    echo "## pnpm root -g"
    pnpm root -g 2>&1 || true
    echo
    echo "## pnpm list -g --depth 0"
    pnpm list -g --depth 0 2>&1 || true
  } > "${out_dir}/pnpm-globals.txt"
else
  write_text_or_note "${out_dir}/pnpm-globals.txt" "未检测到 pnpm：跳过 pnpm 全局包导出。"
fi

# ----------
# report.md（人类可读）
# ----------
formulae_count="$(count_lines "${out_dir}/brew-formulae.txt")"
casks_count="$(count_lines "${out_dir}/brew-casks.txt")"
vscode_ext_count="$(count_lines "${out_dir}/vscode-extensions.txt")"

# 如果对应能力不可用，则把“占位提示行”计数归零，避免误导
if [[ "${brew_available}" != "true" ]]; then
  formulae_count="0"
  casks_count="0"
fi
if [[ "${vscode_available}" != "true" ]]; then
  vscode_ext_count="0"
fi

ide_list=""
terminal_list=""
frontend_list=""
debug_list=""
network_list=""
container_list=""
productivity_list=""
uncat_list=""

if [[ "${brew_available}" == "true" ]]; then
  # 合并 formulae/casks 并做分类（按名称）
  item=""
  while IFS= read -r item; do
    [[ -z "${item}" ]] && continue
    # 若文件是“未检测到 brew...”的提示，则跳过分类
    case "${item}" in
      未检测到\ brew*|无法导出\ brew*) continue ;;
    esac
    case "$(category_of "${item}")" in
      IDE) append_line ide_list "${item}" ;;
      终端) append_line terminal_list "${item}" ;;
      前端核心) append_line frontend_list "${item}" ;;
      调试) append_line debug_list "${item}" ;;
      网络) append_line network_list "${item}" ;;
      容器) append_line container_list "${item}" ;;
      效率) append_line productivity_list "${item}" ;;
      *) append_line uncat_list "${item}" ;;
    esac
  done < "${out_dir}/brew-formulae.txt" || true

  while IFS= read -r item; do
    [[ -z "${item}" ]] && continue
    case "${item}" in
      未检测到\ brew*|无法导出\ brew*) continue ;;
    esac
    case "$(category_of "${item}")" in
      IDE) append_line ide_list "${item}" ;;
      终端) append_line terminal_list "${item}" ;;
      前端核心) append_line frontend_list "${item}" ;;
      调试) append_line debug_list "${item}" ;;
      网络) append_line network_list "${item}" ;;
      容器) append_line container_list "${item}" ;;
      效率) append_line productivity_list "${item}" ;;
      *) append_line uncat_list "${item}" ;;
    esac
  done < "${out_dir}/brew-casks.txt" || true
fi

{
  printf '# mfds audit 报告\n\n'
  printf -- "- 时间戳：\`%s\`\n" "${ts}"
  printf -- "- 输出目录：\`audit-output/%s/\`\n" "${ts}"
  printf -- "- 系统：\`%s\`\n" "$(uname -a 2>/dev/null || true)"
  printf '\n'

  printf '## 导出概览\n\n'
  printf -- '- brew：%s\n' "${brew_available}"
  printf -- '- mas：%s\n' "${mas_available}"
  printf -- '- VS Code CLI（code）：%s\n' "${vscode_available}"
  printf -- '- pnpm：%s\n' "${pnpm_available}"
  printf '\n'
  printf -- '- formula 数量：%s\n' "${formulae_count}"
  printf -- '- cask 数量：%s\n' "${casks_count}"
  printf -- '- VS Code 扩展数量：%s\n' "${vscode_ext_count}"
  printf '\n'

  printf '## 前端工作流（按工具类型粗分）\n\n'
  printf "> 说明：这是基于名称的轻量级分类（case mapping），并非严格准确；你可以在 \`audit/categories.json\` 中补充/维护映射。\n\n"
  write_category_section "IDE" "${ide_list}"
  write_category_section "终端" "${terminal_list}"
  write_category_section "前端核心" "${frontend_list}"
  write_category_section "调试" "${debug_list}"
  write_category_section "网络" "${network_list}"
  write_category_section "容器" "${container_list}"
  write_category_section "效率" "${productivity_list}"
  write_category_section "未分类" "${uncat_list}"

  printf '## notes\n\n'
  if [[ -s "${notes_file}" ]]; then
    while IFS= read -r line; do
      [[ -z "${line}" ]] && continue
      printf -- '- %s\n' "${line}"
    done < "${notes_file}"
    printf '\n'
  else
    printf '_（无）_\n\n'
  fi
} > "${out_dir}/report.md"

# ----------
# report.json（机器可读，尽量最小且稳定）
# ----------
notes_content=""
if [[ -f "${notes_file}" ]]; then
  notes_content="$(cat "${notes_file}" 2>/dev/null || true)"
fi

cat > "${out_dir}/report.json" <<EOF
{
  "timestamp": "$(json_escape "${ts}")",
  "output_dir": "$(json_escape "audit-output/${ts}")",
  "system": "$(json_escape "$(uname -a 2>/dev/null || true)")",
  "brew": {
    "available": ${brew_available},
    "formulae_count": ${formulae_count},
    "casks_count": ${casks_count}
  },
  "mas": {
    "available": ${mas_available}
  },
  "vscode": {
    "available": ${vscode_available},
    "extensions_count": ${vscode_ext_count}
  },
  "pnpm": {
    "available": ${pnpm_available}
  },
  "notes": "$(json_escape "${notes_content}")"
}
EOF

note "导出完成：audit-output/${ts}"
echo "${out_dir}"
