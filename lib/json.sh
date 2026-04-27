#!/usr/bin/env bash
#
# 轻量 JSON 读取库（bash 3.2 兼容）
# - 优先使用 python3 解析（更可靠，支持 dot-path）
# - 不依赖 jq
#
# 约定：
# - dot-path：用 '.' 分隔层级，如：meta.generated_at / brew.taps / node.pnpm.enable_corepack
# - 若路径段是纯数字，则当作数组下标（可选特性）
#

[[ -n "${MFDS_LIB_JSON_LOADED:-}" ]] && return 0
MFDS_LIB_JSON_LOADED="1"

json__has_python3() {
  command -v python3 >/dev/null 2>&1
}

json_get_string() {
  # json_get_string <file> <dot_path>
  # 输出：字符串值（不带引号）
  # 退出码：
  # - 0：成功且非空字符串
  # - 3：成功但字符串为空
  # - 2：路径不存在/类型不匹配
  # - 1：解析失败/入参错误
  local file="$1"
  local path="$2"

  json__has_python3 || return 127

  python3 - "$file" "$path" <<'PY'
import json, sys, re

def get_by_path(obj, path):
    cur = obj
    for seg in (path.split(".") if path else []):
        if seg == "":
            return None, False
        if isinstance(cur, list) and re.fullmatch(r"\d+", seg):
            i = int(seg)
            if 0 <= i < len(cur):
                cur = cur[i]
            else:
                return None, False
        elif isinstance(cur, dict) and seg in cur:
            cur = cur[seg]
        else:
            return None, False
    return cur, True

if len(sys.argv) < 3:
    sys.exit(1)

file_path = sys.argv[1]
dot_path = sys.argv[2]

try:
    with open(file_path, "r", encoding="utf-8") as f:
        data = json.load(f)
except Exception:
    sys.exit(1)

val, ok = get_by_path(data, dot_path)
if not ok or not isinstance(val, str):
    sys.exit(2)

if val == "":
    # 有值但为空：让上层决定是否 fallback
    sys.exit(3)

sys.stdout.write(val)
sys.exit(0)
PY
}

json_get_bool() {
  # json_get_bool <file> <dot_path>
  # 输出：true|false
  # 退出码：
  # - 0：成功
  # - 2：路径不存在/类型不匹配
  # - 1：解析失败/入参错误
  local file="$1"
  local path="$2"

  json__has_python3 || return 127

  python3 - "$file" "$path" <<'PY'
import json, sys, re

def get_by_path(obj, path):
    cur = obj
    for seg in (path.split(".") if path else []):
        if seg == "":
            return None, False
        if isinstance(cur, list) and re.fullmatch(r"\d+", seg):
            i = int(seg)
            if 0 <= i < len(cur):
                cur = cur[i]
            else:
                return None, False
        elif isinstance(cur, dict) and seg in cur:
            cur = cur[seg]
        else:
            return None, False
    return cur, True

if len(sys.argv) < 3:
    sys.exit(1)

file_path = sys.argv[1]
dot_path = sys.argv[2]

try:
    with open(file_path, "r", encoding="utf-8") as f:
        data = json.load(f)
except Exception:
    sys.exit(1)

val, ok = get_by_path(data, dot_path)
if not ok or not isinstance(val, bool):
    sys.exit(2)

sys.stdout.write("true" if val else "false")
sys.exit(0)
PY
}

json_get_array() {
  # json_get_array <file> <dot_path>
  # 输出：每行一个元素（元素若为字符串则原样输出；否则输出 JSON 紧凑串）
  # 退出码：
  # - 0：成功（允许空数组；此时无输出）
  # - 2：路径不存在/类型不匹配
  # - 1：解析失败/入参错误
  local file="$1"
  local path="$2"

  json__has_python3 || return 127

  python3 - "$file" "$path" <<'PY'
import json, sys, re

def get_by_path(obj, path):
    cur = obj
    for seg in (path.split(".") if path else []):
        if seg == "":
            return None, False
        if isinstance(cur, list) and re.fullmatch(r"\d+", seg):
            i = int(seg)
            if 0 <= i < len(cur):
                cur = cur[i]
            else:
                return None, False
        elif isinstance(cur, dict) and seg in cur:
            cur = cur[seg]
        else:
            return None, False
    return cur, True

if len(sys.argv) < 3:
    sys.exit(1)

file_path = sys.argv[1]
dot_path = sys.argv[2]

try:
    with open(file_path, "r", encoding="utf-8") as f:
        data = json.load(f)
except Exception:
    sys.exit(1)

val, ok = get_by_path(data, dot_path)
if not ok or not isinstance(val, list):
    sys.exit(2)

out_lines = []
for x in val:
    if isinstance(x, str):
        out_lines.append(x)
    else:
        out_lines.append(json.dumps(x, ensure_ascii=False, separators=(",", ":")))

sys.stdout.write("\n".join(out_lines))
sys.exit(0)
PY
}

