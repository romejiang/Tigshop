#!/usr/bin/env bash
# FastShop CDN 缓存刷新（Phase 2 新增资产）
# 依据：.planning/phases/02-docker/02-RESEARCH.md Code Example C-5 末段 + 02-CONTEXT.md D-06/D-16
# 执行位置：【本机 Mac】；幂等：重复刷新仅产生新任务，无副作用；回滚：无需回滚（刷新为缓存失效动作）
set -euo pipefail

# 提醒（P-09）：两个 bucket 的静态网站托管四项配置属控制台一次性操作——默认首页 index.html、
# 默认 404 页 index.html、错误文档响应码 200、子目录首页不开通；未配置前 SPA 深链刷新会 404。
# 逐条步骤见 scripts/README.md OSS 章节（02-03 手册）。
#
# D-16 红线：凭证走 aliyun CLI 的 profile everything（region cn-beijing），命令行零密钥。

# --- 按端执行：位置参数 admin | h5（缺省 all 两端全刷），供 deploy-admin/h5 一键编排复用 ---
SIDE="${1:-all}"
case "$SIDE" in
  admin|h5|all) ;;
  *) echo "[FAIL] 用法：cdn-refresh.sh [admin|h5]（缺省两端全刷）" >&2; exit 1 ;;
esac

# --- 前置检查：aliyun CLI 可用且 profile everything 已配置 ---
command -v aliyun >/dev/null 2>&1 \
  || { echo "[FAIL] 缺少 aliyun CLI——请按 scripts/README.md 前端发布章节安装并配置" >&2; exit 1; }
# 注：此处不用 `aliyun ... | grep -q`（pipefail 下 grep 命中即退、上游进程收 SIGPIPE 被杀，
# 管道判失败导致偶发误报——UAT 实证）。先捕获输出，再以 printf（内建）管道判定。
ALIYUN_PROFILES=$(aliyun configure list 2>/dev/null || true)
printf '%s' "$ALIYUN_PROFILES" | grep -q 'everything' \
  || { echo "[FAIL] aliyun CLI 未配置 profile everything——请先执行 aliyun configure --profile everything（见 scripts/README.md 前端发布章节）" >&2; exit 1; }
echo "[OK] 前置检查通过：aliyun CLI / profile everything 齐备（D-16）"

# --- 主逻辑：目标端新加速域名的 HTTP/HTTPS 各做一次目录级刷新，返回 RefreshTaskId 供控制台核对 ---
# 新 CDN 两种协议都直接提供页面；逐协议刷新避免任一侧继续提供旧入口资产。
SUBMITTED=0
if [ "$SIDE" = "admin" ] || [ "$SIDE" = "all" ]; then
  echo "--- 刷新 https://admin.zhiditang.com/ （目录级，D-09） ---"
  aliyun cdn RefreshObjectCaches --profile everything --region cn-beijing \
    --ObjectPath 'https://admin.zhiditang.com/' --ObjectType Directory
  SUBMITTED=$((SUBMITTED + 1))
  echo "--- 刷新 http://admin.zhiditang.com/ （目录级） ---"
  aliyun cdn RefreshObjectCaches --profile everything --region cn-beijing \
    --ObjectPath 'http://admin.zhiditang.com/' --ObjectType Directory
  SUBMITTED=$((SUBMITTED + 1))
fi
if [ "$SIDE" = "h5" ] || [ "$SIDE" = "all" ]; then
  echo "--- 刷新 https://h5.zhiditang.com/ （目录级，D-08） ---"
  aliyun cdn RefreshObjectCaches --profile everything --region cn-beijing \
    --ObjectPath 'https://h5.zhiditang.com/' --ObjectType Directory
  SUBMITTED=$((SUBMITTED + 1))
  echo "--- 刷新 http://h5.zhiditang.com/ （目录级） ---"
  aliyun cdn RefreshObjectCaches --profile everything --region cn-beijing \
    --ObjectPath 'http://h5.zhiditang.com/' --ObjectType Directory
  SUBMITTED=$((SUBMITTED + 1))
fi

echo ""
echo "已提交 ${SUBMITTED} 个目录级刷新任务（上方 RefreshTaskId 可在阿里云 CDN 控制台核对）。"
echo "目录刷新通常数分钟内生效——可用无痕窗口访问对应加速域名，或 curl 带随机参数（如 ?v=12345）验证缓存已更新。"
