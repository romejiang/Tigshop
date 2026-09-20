#!/usr/bin/env bash
# FastShop H5 生产构建（Phase 2 新增资产）
# 依据：.planning/phases/02-docker/02-RESEARCH.md Code Example C-5 上半段 + 02-CONTEXT.md D-07/D-14
# 执行位置：【本机 Mac】；幂等：npm ci 锁文件安装与 uni build 均可重复执行，无累积副作用；回滚：git 检出旧版本后重新构建
set -euo pipefail

# --- 定位仓库根与前端目录（脚本可从任意目录调用） ---
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"
APP_DIR="view/Tigshop-Uniapp"
ENV_FILE="${APP_DIR}/.env.production"

# --- 守门断言（先于一切重活，T-02-10：目标 API 地址缺失即拒绝打包） ---
# .env.production 受本地 secret-handling 权限保护，由用户按 02-03 手册逐字写入目标值，本脚本只做守门校验
fail_guard() {
  echo "[FAIL] $1" >&2
  echo "       请按 scripts/README.md 前端构建章节写入 .env.production 目标值" >&2
  exit 1
}

[ -f "$ENV_FILE" ] || fail_guard "${ENV_FILE} 不存在"
# 整行精确匹配（允许行尾空白/CRLF）；值被改错（如指向 localhost）同样拒绝打包
grep -q '^VITE_API_URL=https://api.shop.everythingisnumber.cn[[:space:]]*$' "$ENV_FILE" \
  || fail_guard "${ENV_FILE} 缺少目标值 VITE_API_URL=https://api.shop.everythingisnumber.cn"
grep -q '^VITE_API_PREFIX=/api/[[:space:]]*$' "$ENV_FILE" \
  || fail_guard "${ENV_FILE} 缺少目标值 VITE_API_PREFIX=/api/"
echo "[OK] 守门断言通过：.env.production 两条目标值齐备（D-07）"

# --- 前置检查：npm 可用（D-14 本机构建） ---
command -v npm >/dev/null 2>&1 \
  || { echo "[FAIL] 缺少 npm——请先安装 Node.js（见 scripts/README.md 前端构建章节）" >&2; exit 1; }

# --- 主逻辑：锁文件安装 + 生产构建（仅用既有 npm script 名，不自造构建命令；输出原样透传） ---
cd "$APP_DIR"
npm ci
npm run build:h5

# --- 验证：产物存在且非空 + 产物 js 抽查 API 域名注入成功（与 build-admin.sh 对称，IN-01） ---
cd "$REPO_ROOT"
[ -s "view/Tigshop-Uniapp/dist/build/h5/index.html" ] \
  || { echo "[FAIL] 产物 view/Tigshop-Uniapp/dist/build/h5/index.html 不存在或为空——构建异常" >&2; exit 1; }
if ! grep -rq --include='*.js' 'api\.shop\.everythingisnumber\.cn' "view/Tigshop-Uniapp/dist/build/h5"; then
  echo "[FAIL] 产物 js 中未抽查到 api.shop.everythingisnumber.cn——API 地址未注入，请检查 ${ENV_FILE}" >&2
  exit 1
fi
echo "[OK] 产物验证通过：dist/build/h5/index.html 存在且非空；产物 js 已抽查到 API 域名注入"

echo ""
echo "H5 构建完成，产物目录：view/Tigshop-Uniapp/dist/build/h5/"
echo "下一步：执行 ./scripts/oss-upload.sh 上传产物到 OSS，再执行 ./scripts/cdn-refresh.sh 刷新 CDN"
