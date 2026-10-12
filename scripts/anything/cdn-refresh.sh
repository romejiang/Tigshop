#!/usr/bin/env bash
# anything CDN 缓存刷新（scripts/anything/ 新增资产；骨架照 scripts/cdn-refresh.sh）
# 执行位置：【本机 Mac】；幂等：重复刷新仅产生新任务，无副作用；回滚：无需回滚（刷新为缓存失效动作）
#
# 提醒（P-09）：两个 bucket 的静态网站托管四项配置属控制台一次性操作——默认首页 index.html、
# 默认 404 页 index.html、错误文档响应码 200、子目录首页不开通；未配置前 SPA 深链刷新会 404。
# 逐条步骤见 scripts/anything/README.md 第 1 章。
#
# 凭证红线（D-00/D-16）：凭证走 aliyun CLI 的 profile 体系，命令行零密钥。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/anything.sh
source "${SCRIPT_DIR}/lib/anything.sh"
load_config "${SCRIPT_DIR}"

require_var ADMIN_DOMAIN "见 scripts/anything/config.env（后台前端域名）"
require_var H5_DOMAIN "见 scripts/anything/config.env（H5 前端域名）"
require_var ALIYUN_PROFILE "见 scripts/anything/config.env（aliyun CLI profile 名）"
require_var ALIYUN_REGION "见 scripts/anything/config.env（刷新 CDN 时的 region）"

# --- 按端执行：位置参数 admin | h5（缺省 all 两端全刷），供 deploy-admin/h5 一键编排复用 ---
SIDE="${1:-all}"
case "$SIDE" in
  admin|h5|all) ;;
  *) echo "[FAIL] 用法：cdn-refresh.sh [admin|h5]（缺省两端全刷）" >&2; exit 1 ;;
esac

# --- 前置检查：aliyun CLI 可用且 profile 已配置 ---
require_cmd aliyun "请按 scripts/anything/README.md 第 1 章安装并配置"
# 注：此处不用 `aliyun ... | grep -q`（pipefail 下 grep 命中即退、上游进程收 SIGPIPE 被杀，
# 管道判失败导致偶发误报——upstream UAT 实证）。先捕获输出，再以 printf（内建）管道判定。
ALIYUN_PROFILES=$(aliyun configure list 2>/dev/null || true)
printf '%s' "$ALIYUN_PROFILES" | grep -q "$ALIYUN_PROFILE" \
  || { echo "[FAIL] aliyun CLI 未配置 profile ${ALIYUN_PROFILE}——请先执行 aliyun configure --profile ${ALIYUN_PROFILE}（见手册第 1 章）" >&2; exit 1; }
echo "[OK] 前置检查通过：aliyun CLI / profile ${ALIYUN_PROFILE} 齐备"

# --- 主逻辑：目标端加速域名做一次目录级刷新，返回的 RefreshTaskId 原样打印供控制台核对 ---
SUBMITTED=0
if [ "$SIDE" = "admin" ] || [ "$SIDE" = "all" ]; then
  echo "--- 刷新 https://${ADMIN_DOMAIN}/ （目录级） ---"
  aliyun cdn RefreshObjectCaches --profile "$ALIYUN_PROFILE" --region "$ALIYUN_REGION" \
    --ObjectPath "https://${ADMIN_DOMAIN}/" --ObjectType Directory
  SUBMITTED=$((SUBMITTED + 1))
fi
if [ "$SIDE" = "h5" ] || [ "$SIDE" = "all" ]; then
  echo "--- 刷新 https://${H5_DOMAIN}/ （目录级） ---"
  aliyun cdn RefreshObjectCaches --profile "$ALIYUN_PROFILE" --region "$ALIYUN_REGION" \
    --ObjectPath "https://${H5_DOMAIN}/" --ObjectType Directory
  SUBMITTED=$((SUBMITTED + 1))
fi

echo ""
echo "已提交 ${SUBMITTED} 个目录级刷新任务（上方 RefreshTaskId 可在阿里云 CDN 控制台核对）。"
echo "目录刷新通常数分钟内生效——可用无痕窗口访问对应加速域名，或 curl 带随机参数（如 ?v=12345）验证缓存已更新。"
