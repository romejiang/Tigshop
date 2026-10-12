#!/usr/bin/env bash
# anything 前端产物 OSS 上传（scripts/anything/ 新增资产；骨架照 scripts/oss-upload.sh）
# 执行位置：【本机 Mac】；幂等：-u 增量同步，重跑仅传差异，无累积副作用；回滚：OSS 控制台回退或重新上传旧产物
#
# 提醒（P-09）：两个 bucket 的静态网站托管四项配置属控制台一次性操作——默认首页 index.html、
# 默认 404 页 index.html、错误文档响应码 200、子目录首页不开通；未配置前 SPA 深链刷新会 404。
# 逐条步骤见 scripts/anything/README.md 第 1 章。
#
# 凭证红线（D-00/D-15）：命令行只出现 profile 名（非密钥）；凭证由 aliyun CLI 的 profile 体系管理。
# 本套件不读仓库根 .env.local（属另一实例）。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
cd "$REPO_ROOT"

# shellcheck source=lib/anything.sh
source "${SCRIPT_DIR}/lib/anything.sh"
load_config "${SCRIPT_DIR}"

# 新鲜度门与对象存在性抽查的匹配模式都由 API_DOMAIN 拼出——键缺失时模式退化恒真，必须先拒绝
require_var API_DOMAIN "见 scripts/anything/config.env（后端 API 域名）"
require_var ADMIN_BUCKET "见 scripts/anything/config.env（Admin 产物 bucket）"
require_var H5_BUCKET "见 scripts/anything/config.env（H5 产物 bucket）"

# --- 按端执行：位置参数 admin | h5（缺省 all 两端全传），供 deploy-admin/h5 一键编排复用 ---
SIDE="${1:-all}"
case "$SIDE" in
  admin|h5|all) ;;
  *) echo "[FAIL] 用法：oss-upload.sh [admin|h5]（缺省两端全传）" >&2; exit 1 ;;
esac

# --- 前置检查一：aliyun CLI 可用 ---
require_cmd aliyun "请按 scripts/anything/README.md 第 1 章安装并配置 profile ${ALIYUN_PROFILE}"

# --- 前置检查二：profile 已配置 ---
# 注：不用 `aliyun configure list | grep -q`（pipefail 下 grep 命中即退、上游收 SIGPIPE 被杀致误报，
# upstream UAT 实证）——先捕获输出，再以 printf（内建）管道判定
ALIYUN_PROFILES=$(aliyun configure list 2>/dev/null || true)
printf '%s' "$ALIYUN_PROFILES" | grep -q "$ALIYUN_PROFILE" \
  || { echo "[FAIL] aliyun CLI 未配置 profile ${ALIYUN_PROFILE}——请执行 aliyun configure --profile ${ALIYUN_PROFILE}（见手册第 1 章）" >&2; exit 1; }

# --- 前置检查三：产物目录存在且入口非空 ---
if [ "$SIDE" = "admin" ] || [ "$SIDE" = "all" ]; then
  [ -d "view/Tigshop-Admin/admin-dist" ] \
    || { echo "[FAIL] 产物目录 view/Tigshop-Admin/admin-dist/ 不存在——请先执行 ./scripts/anything/build-admin.sh" >&2; exit 1; }
  [ -s "view/Tigshop-Admin/admin-dist/index.html" ] \
    || { echo "[FAIL] view/Tigshop-Admin/admin-dist/index.html 缺失或为空——请重新执行 ./scripts/anything/build-admin.sh" >&2; exit 1; }
fi
if [ "$SIDE" = "h5" ] || [ "$SIDE" = "all" ]; then
  [ -d "view/Tigshop-Uniapp/dist/build/h5" ] \
    || { echo "[FAIL] 产物目录 view/Tigshop-Uniapp/dist/build/h5/ 不存在——请先执行 ./scripts/anything/build-h5.sh" >&2; exit 1; }
  [ -s "view/Tigshop-Uniapp/dist/build/h5/index.html" ] \
    || { echo "[FAIL] view/Tigshop-Uniapp/dist/build/h5/index.html 缺失或为空——请重新执行 ./scripts/anything/build-h5.sh" >&2; exit 1; }
fi

# --- 前置检查四（本套件新增的**新鲜度门**）：待传产物必须是**本实例**构建的 ---
# 堵的是「把另一实例的产物传进本实例 bucket」这条真实存在的跨实例污染路径：
# 两个实例共用同一份产物目录（view/Tigshop-Admin/admin-dist/、view/Tigshop-Uniapp/dist/build/h5/，
# 路径由前端工程决定、改不动），构建与上传不配对就会互相污染。
# 判据的 include glob 用 *js（等价覆盖 *.js/*.cjs/*.mjs）；整参数引号，避免 * 被 shell 路径名展开。
if [ "$SIDE" = "admin" ] || [ "$SIDE" = "all" ]; then
  grep -rq "--include=*js" "$API_DOMAIN" view/Tigshop-Admin/admin-dist \
    || { echo "[FAIL] Admin 产物内未命中本实例 API 域名——产物目录是两个实例共用的同一份，很可能刚才构建的是另一个实例；请先跑 ./scripts/anything/build-admin.sh 再上传" >&2; exit 1; }
fi
if [ "$SIDE" = "h5" ] || [ "$SIDE" = "all" ]; then
  grep -rq "--include=*js" "$API_DOMAIN" view/Tigshop-Uniapp/dist/build/h5 \
    || { echo "[FAIL] H5 产物内未命中本实例 API 域名——产物目录是两个实例共用的同一份，很可能刚才构建的是另一个实例；请先跑 ./scripts/anything/build-h5.sh 再上传" >&2; exit 1; }
fi
echo "[OK] 前置检查通过：aliyun CLI / profile ${ALIYUN_PROFILE} / ${SIDE} 端产物齐备且含本实例 API 域名（新鲜度门）"

# --- 主逻辑：增量同步到本实例 bucket ---
# 参数顺序固定为「urls 在前、flags 在后」（本机实测：flags 在 urls 前会被 aliyun oss 误解析为
# oss→oss 拷贝报 invalid url）；-r 递归、-u 增量、-f 免确认
if [ "$SIDE" = "admin" ] || [ "$SIDE" = "all" ]; then
  echo "--- 上传 Admin 产物 → oss://${ADMIN_BUCKET}/ ---"
  aliyun oss cp view/Tigshop-Admin/admin-dist/ "oss://${ADMIN_BUCKET}/" -r -u -f --profile "$ALIYUN_PROFILE"
  echo "--- 抽查 admin index.html 对象存在性 ---"
  aliyun oss ls "oss://${ADMIN_BUCKET}/index.html" --profile "$ALIYUN_PROFILE"
fi
if [ "$SIDE" = "h5" ] || [ "$SIDE" = "all" ]; then
  echo "--- 上传 H5 产物 → oss://${H5_BUCKET}/ ---"
  aliyun oss cp view/Tigshop-Uniapp/dist/build/h5/ "oss://${H5_BUCKET}/" -r -u -f --profile "$ALIYUN_PROFILE"
  echo "--- 抽查 h5 index.html 对象存在性 ---"
  aliyun oss ls "oss://${H5_BUCKET}/index.html" --profile "$ALIYUN_PROFILE"
fi

echo ""
if [ "$SIDE" = "all" ]; then
  echo "OSS 上传完成（两端）。下一步：执行 ./scripts/anything/cdn-refresh.sh 刷新两个 CDN 加速域名缓存"
else
  echo "OSS 上传完成（${SIDE} 端）。下一步：执行 ./scripts/anything/cdn-refresh.sh ${SIDE} 刷新对应 CDN 缓存"
fi
