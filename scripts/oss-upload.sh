#!/usr/bin/env bash
# FastShop 前端产物 OSS 上传（Phase 2 新增资产）
# 依据：.planning/phases/02-docker/02-RESEARCH.md Code Example C-5 中段 + 02-CONTEXT.md D-08/D-09/D-15
# 执行位置：【本机 Mac】；幂等：-u 增量同步，重跑仅传差异，无累积副作用；回滚：OSS 控制台回退或重新上传旧产物
set -euo pipefail

# 提醒（P-09）：两个 bucket 的静态网站托管四项配置属控制台一次性操作——默认首页 index.html、
# 默认 404 页 index.html、错误文档响应码 200、子目录首页不开通；未配置前 SPA 深链刷新会 404。
# 逐条步骤见 scripts/README.md OSS 章节（02-03 手册）。
#
# 工具决策（2026-09-21）：统一走 aliyun CLI 的 oss 模块 + profile everything（与 cdn-refresh 同一账号体系），
# 不再使用 ossutil64/本机 ~/.ossutilconfig（后者属其他项目账号且 ossutil v1 不支持多 profile）。
# 注：`aliyun oss` 官方标记废弃（建议 ossutil），按用户决策仍采用；若未来 aliyun CLI 移除该模块，
# 回退方案 = ossutil + 项目内 .env.oss（完整实现见历史提交 3876f65a）。
# D-15 红线：命令行只出现 profile 名（非密钥）；凭证由 aliyun CLI 配置体系管理。

# --- 定位仓库根（脚本可从任意目录调用） ---
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

ALIYUN_PROFILE="everything"

# --- 按端执行：位置参数 admin | h5（缺省 all 两端全传），供 deploy-admin/h5 一键编排复用 ---
SIDE="${1:-all}"
case "$SIDE" in
  admin|h5|all) ;;
  *) echo "[FAIL] 用法：oss-upload.sh [admin|h5]（缺省两端全传）" >&2; exit 1 ;;
esac

# --- 前置检查一：aliyun CLI 可用 ---
command -v aliyun >/dev/null 2>&1 \
  || { echo "[FAIL] 缺少 aliyun CLI——请按 scripts/README.md 第 1.4 节安装并配置 profile ${ALIYUN_PROFILE}" >&2; exit 1; }

# --- 前置检查二：profile ${ALIYUN_PROFILE} 已配置 ---
# 注：不用 `aliyun configure list | grep -q`（pipefail 下 grep 命中即退、上游收 SIGPIPE 被杀致误报，
# 与 cdn-refresh 同因，UAT 实证）——先捕获输出，再以 printf（内建）管道判定。
ALIYUN_PROFILES=$(aliyun configure list 2>/dev/null || true)
printf '%s' "$ALIYUN_PROFILES" | grep -q "$ALIYUN_PROFILE" \
  || { echo "[FAIL] aliyun CLI 未配置 profile ${ALIYUN_PROFILE}——请执行 aliyun configure --profile ${ALIYUN_PROFILE}（见 scripts/README.md 第 1.4 节）" >&2; exit 1; }

# --- 前置检查三：目标端产物目录存在且入口文件非空（缺失即提示先跑构建脚本） ---
if [ "$SIDE" = "admin" ] || [ "$SIDE" = "all" ]; then
  [ -d "view/Tigshop-Admin/admin-dist" ] \
    || { echo "[FAIL] 产物目录 view/Tigshop-Admin/admin-dist/ 不存在——请先执行 ./scripts/build-admin.sh" >&2; exit 1; }
  [ -s "view/Tigshop-Admin/admin-dist/index.html" ] \
    || { echo "[FAIL] view/Tigshop-Admin/admin-dist/index.html 缺失或为空——请重新执行 ./scripts/build-admin.sh" >&2; exit 1; }
fi
if [ "$SIDE" = "h5" ] || [ "$SIDE" = "all" ]; then
  [ -d "view/Tigshop-Uniapp/dist/build/h5" ] \
    || { echo "[FAIL] 产物目录 view/Tigshop-Uniapp/dist/build/h5/ 不存在——请先执行 ./scripts/build-h5.sh" >&2; exit 1; }
  [ -s "view/Tigshop-Uniapp/dist/build/h5/index.html" ] \
    || { echo "[FAIL] view/Tigshop-Uniapp/dist/build/h5/index.html 缺失或为空——请重新执行 ./scripts/build-h5.sh" >&2; exit 1; }
fi
echo "[OK] 前置检查通过：aliyun CLI / profile ${ALIYUN_PROFILE} / ${SIDE} 端产物目录齐备"

# --- 主逻辑：增量同步到既定 bucket ---
# 参数顺序固定为「urls 在前、flags 在后」（本机实测：flags 在 urls 前会被 aliyun oss 误解析为
# oss→oss 拷贝报 invalid url）；-r 递归、-u 增量、-f 免确认
if [ "$SIDE" = "admin" ] || [ "$SIDE" = "all" ]; then
  echo "--- 上传 Admin 产物 → oss://admin-shop-yang/ （D-09） ---"
  aliyun oss cp view/Tigshop-Admin/admin-dist/ oss://admin-shop-yang/ -r -u -f --profile "$ALIYUN_PROFILE"
  echo "--- 抽查 admin index.html 对象存在性 ---"
  aliyun oss ls oss://admin-shop-yang/index.html --profile "$ALIYUN_PROFILE"
fi
if [ "$SIDE" = "h5" ] || [ "$SIDE" = "all" ]; then
  echo "--- 上传 H5 产物 → oss://h5-shop-yang/ （D-08） ---"
  aliyun oss cp view/Tigshop-Uniapp/dist/build/h5/ oss://h5-shop-yang/ -r -u -f --profile "$ALIYUN_PROFILE"
  echo "--- 抽查 h5 index.html 对象存在性 ---"
  aliyun oss ls oss://h5-shop-yang/index.html --profile "$ALIYUN_PROFILE"
fi

echo ""
if [ "$SIDE" = "all" ]; then
  echo "OSS 上传完成（两端）。下一步：执行 ./scripts/cdn-refresh.sh 刷新两个 CDN 加速域名缓存"
else
  echo "OSS 上传完成（${SIDE} 端）。下一步：执行 ./scripts/cdn-refresh.sh ${SIDE} 刷新对应 CDN 缓存"
fi
