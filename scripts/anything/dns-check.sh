#!/usr/bin/env bash
# anything DNS 判据检查（scripts/anything/ 新增资产；只读）
# 执行位置：【本机 Mac】；幂等：纯查询，可任意重跑；退出码：任一判据不成立即非零
#
# ── 为什么不用 dig（规划期实测事实，三类常见补救全部失效）──────────────────────────────
# 本机（macOS + 代理/伪 IP 环境）的 UDP/53 查询被代理劫持：
#   `dig +short`、`dig @8.8.8.8`、`dig @1.1.1.1` 对**根本不存在的域名**也返回 198.18.0.0/15 一类假地址；
#   `dig +trace` 连根服务器的应答都来自 198.18.0.220。自检现象：查一个必然不存在的名字也会拿到地址。
# 因此本脚本与手册一律不把 dig 结果当判据。当前环境里可信的只有两个：
#   ① DoH（`https://dns.alidns.com/resolve`，走 HTTPS，不被 53/UDP 劫持）——本脚本用它；
#   ② 与 DNS 无关的 `curl --resolve`（把域名直接钉到 IP，绕开解析）——脚本末尾给组装命令。
#
# ── 为什么判据是「等于服务器 IP 且不等于通配基线」而不是「能解析」──────────────────────
# 父域存在 `*` 通配 A 记录且指向**另一台服务器**：本实例的域名「能解析」毫无意义——
# 通配解析会替它作答。若不是「解析结果等于 SERVER_PUBLIC_IP 且不等于通配基线」，
# 就说明记录未生效、仍被通配吃掉；此时给 Caddy 加域名段，Let's Encrypt 的校验会被通配解析
# 夺走并持续失败，直到触发速率限制（P-06 的加强版）。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/anything.sh
source "${SCRIPT_DIR}/lib/anything.sh"
load_config "${SCRIPT_DIR}"

require_var API_DOMAIN "见 scripts/anything/config.env（后端 API 域名）"
require_var H5_DOMAIN "见 scripts/anything/config.env（H5 前端域名）"
require_var ADMIN_DOMAIN "见 scripts/anything/config.env（后台前端域名）"
# SERVER_PUBLIC_IP 是判据的比对目标（不是消息里的键名），单独给出更清楚的提示
if [ -z "${SERVER_PUBLIC_IP:-}" ]; then
  echo "[FAIL] 必需配置项 SERVER_PUBLIC_IP 未设置——见 scripts/anything/config.env（服务器公网 IP，DNS 判据的比对目标）" >&2
  exit 1
fi

DOH="https://dns.alidns.com/resolve"
FAILED=0

# DoH 查询：第 1 个输出行＝Status（0 成功 / 3 NXDOMAIN），其后每个 Answer 的 data 一行
# 判据是「A 记录值」或「CNAME 目标」——两种记录形态都可能出现，故一并取出，由调用方按语义判定
doh_query() {
  local name="$1" resp
  resp=$(curl -s --max-time 8 "${DOH}?name=${name}&type=A" 2>/dev/null || true)
  if [ -z "$resp" ]; then echo "999"; return 0; fi
  # 注：不引 jq 依赖，用 sed 取字段（响应为单行 JSON）
  printf '%s\n' "$resp" | sed -n 's/.*"Status":\([0-9]*\).*/\1/p' | head -1
  printf '%s\n' "$resp" | grep -o '"data":"[^"]*"' | sed 's/"data":"//; s/"$//' || true
}

is_ipv4() { case "$1" in [0-9]*.[0-9]*.[0-9]*.[0-9]*) return 0 ;; *) return 1 ;; esac; }

# ── ① 通配基线：查一个必然不存在的随机子域名，拿到「通配默认值」 ──
# 它可能是 A 地址，也可能是 CNAME 目标；两种都要记，判据才对得上
_SUFFIX="$API_DOMAIN"
case "$_SUFFIX" in *.*) _SUFFIX="${_SUFFIX#*.}" ;; esac
_WILDCARD_NAME="dns-check-$(date +%s)-${RANDOM}.${_SUFFIX}"

set +e
_WC_OUT=$(doh_query "$_WILDCARD_NAME")
_WC_ST=$(printf '%s\n' "$_WC_OUT" | head -1)
_WC_DATA=$(printf '%s\n' "$_WC_OUT" | sed -n '2p')
set -e
_WILDCARD="$_WC_DATA"
echo "【通配基线】随机不存在域名 ${_WILDCARD_NAME} → Status=${_WC_ST} data=${_WC_DATA:-（无）}"
if [ "$_WC_ST" = "3" ] || [ "$_WC_ST" = "999" ] || [ -z "$_WC_DATA" ]; then
  echo "[INFO] 未检出通配记录（基线为空，父域 ${_SUFFIX} 是精确记录制）——判据退化为「等于 SERVER_PUBLIC_IP」即可"
  _WILDCARD=""
else
  echo "[INFO] 检出通配记录：基线 ${_WILDCARD}——任何解析到该值的记录都等于「未生效」"
fi

echo ""
echo "===== 三个域名的判据（任一不成立即非零退出） ====="

# ── ② API 域名：必须是 A 记录且**等于** SERVER_PUBLIC_IP，且不得等于通配基线 ──
_api_out=$(doh_query "$API_DOMAIN")
_api_st=$(printf '%s\n' "$_api_out" | head -1)
_api_data=$(printf '%s\n' "$_api_out" | sed -n '2p')
if [ "$_api_st" = "3" ]; then
  echo "[FAIL] ${API_DOMAIN} → NXDOMAIN（记录不存在，请按手册第 2 章添加 A 记录）"
  FAILED=1
elif [ "$_api_st" != "0" ] || [ -z "$_api_data" ]; then
  echo "[FAIL] ${API_DOMAIN} → DoH 查询异常（Status=${_api_st}）——检查本机到 dns.alidns.com 的 HTTPS 连通性"
  FAILED=1
elif is_ipv4 "$_api_data"; then
  if [ "$_api_data" = "$SERVER_PUBLIC_IP" ]; then
    echo "[ OK ] ${API_DOMAIN} → ${_api_data}（等于 SERVER_PUBLIC_IP）"
  elif [ -n "$_WILDCARD" ] && [ "$_api_data" = "$_WILDCARD" ]; then
    echo "[FAIL] ${API_DOMAIN} → ${_api_data}——等于**通配基线**：记录未生效，仍被 * 通配解析吃掉（指向另一台服务器）"
    FAILED=1
  else
    echo "[FAIL] ${API_DOMAIN} → ${_api_data}，不等于 SERVER_PUBLIC_IP（${SERVER_PUBLIC_IP}）——记录指向了别的地址"
    FAILED=1
  fi
else
  echo "[FAIL] ${API_DOMAIN} → ${_api_data} 不是 IPv4 地址（API 域名应为 A 记录指向服务器公网 IP，不应是 CNAME）"
  FAILED=1
fi

# ── ③ H5 / ADMIN 域名：CNAME 指向 CDN，具体值由 CDN 控制台给、脚本不预设；
#      唯一必须成立的是「不为 NXDOMAIN 且不等于通配基线」——等于基线即「仍被通配吃掉」──
for d in "$H5_DOMAIN" "$ADMIN_DOMAIN"; do
  _out=$(doh_query "$d")
  _st=$(printf '%s\n' "$_out" | head -1)
  _data=$(printf '%s\n' "$_out" | sed -n '2p')
  if [ "$_st" = "3" ]; then
    echo "[FAIL] ${d} → NXDOMAIN（记录不存在，请按手册第 2 章添加指向 CDN 的 CNAME 记录）"
    FAILED=1
  elif [ "$_st" != "0" ] || [ -z "$_data" ]; then
    echo "[FAIL] ${d} → DoH 查询异常（Status=${_st}）"
    FAILED=1
  elif [ -n "$_WILDCARD" ] && [ "$_data" = "$_WILDCARD" ]; then
    echo "[FAIL] ${d} → ${_data}——等于**通配基线**：记录未生效，仍被 * 通配解析吃掉"
    FAILED=1
  else
    echo "[ OK ] ${d} → ${_data}（非 NXDOMAIN 且不等于通配基线）"
  fi
done

echo ""
echo "===== 服务层探针（与 DNS 无关，用于区分「记录没生效」与「服务器没起来」） ====="
echo "DNS 判据不成立时，先用下面这条确认服务器本身是否可达——它绕开解析、把域名直接钉到 IP："
echo "  curl -s -o /dev/null -w '%{http_code}\\n' --resolve ${API_DOMAIN}:443:${SERVER_PUBLIC_IP} https://${API_DOMAIN}/api/common/config/base"
echo "  （返回 200 = 服务器与证书都好，问题在 DNS 记录；连接失败/证书错 = 服务器侧未就绪，回手册第 5-7 章）"

echo ""
if [ "$FAILED" -ne 0 ]; then
  echo "DNS 判据未通过——记录生效前**不要**进手册第 8 章（Caddy 上线）；等 DNS 传播后重跑本脚本"
  exit 1
fi
echo "[ OK ] DNS 判据全部通过——下一步：用上面的 curl --resolve 探针复核服务层，随后进手册第 8 章（Caddy drop-in 上线）"
