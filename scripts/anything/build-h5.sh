#!/usr/bin/env bash
# anything H5 生产构建（scripts/anything/ 新增资产；骨架照 scripts/build-h5.sh）
# 执行位置：【本机 Mac】；幂等：npm ci 锁文件安装与 uni build:h5 均可重复执行，无累积副作用；回滚：git 检出旧版本后重新构建
#
# 与 fastshop 版 build-h5.sh 的差异（同 build-admin.sh 的①~③，另加 VITE_STATIC_RESOURCE 守门）：
#   ① 取值来源＝scripts/anything/config.env（零硬编码）；本脚本不读仓库根 .env.local（属另一实例）
#   ② 不校验、不改写 view/Tigshop-Uniapp/.env.production（那是另一实例的线上配置），
#      改为生成 .env.production.local 覆盖本次构建，并在构建后由 trap 无条件删除
#   ③ 产物 js 正断言本实例 API 域名（该值只可能来自本次生成的 .local，理由同 build-admin.sh 的 trap 注释）
set -euo pipefail

# --- 定位仓库根与前端目录（脚本可从任意目录调用） ---
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$REPO_ROOT"

# --- 配置来源（本套件唯一落点；已 export 的同名环境变量优先） ---
SCRIPT_DIR="${REPO_ROOT}/scripts/anything"
# shellcheck source=lib/anything.sh
source "${SCRIPT_DIR}/lib/anything.sh"
load_config "${SCRIPT_DIR}"

APP_DIR="view/Tigshop-Uniapp"
ENV_LOCAL="${APP_DIR}/.env.production.local"

# --- 必需键（先于一切动作）：三条守门断言的匹配模式都由这两个键拼出，键缺失时模式退化为空串而恒真，
#     必须在最前面就带着键名拒绝（缺配置运行一次即非零退出的机械证据） ---
require_var API_DOMAIN "见 scripts/anything/config.env（后端 API 域名，DNS 记录类型 A → 服务器公网 IP）"
require_var H5_DOMAIN "见 scripts/anything/config.env（H5 前端域名，同时是 VITE_STATIC_RESOURCE 的宿主）"

# --- ① 生成本次构建的环境覆盖文件 ---
umask 077
cat > "$ENV_LOCAL" <<EOF
VITE_NODE_ENV = production

# api请求地址（本次构建注入：anything 实例）
VITE_API_URL=https://${API_DOMAIN}
# api请求地址前缀
VITE_API_PREFIX=/api/
# 图片请求地址——**必须是带协议的完整 URL**：staticResource() 用 isUrl() 判定，
# 值不是 URL 时会退化成 \${VITE_API_URL}/\${值}/... 拼到 API 域名上；而生产 vhost 是 API-only
# （docker/nginx/prod.conf：API 之外一律 404），该路径必然 404、全站图标不显示。
# 图标随 H5 产物发布到 OSS，走 H5 域名自身。
VITE_STATIC_RESOURCE = https://${H5_DOMAIN}/static/mini
# socket请求地址（留空）
VITE_SOCKET_URL =

VITE_IS_MERCHANT = 0
VITE_IS_PRO = 0
VITE_IS_B2B = 0
VITE_IS_OVERSEAS = 0
VITE_PROXY = 0
EOF

# --- trap：无条件删除 .local（覆盖正常退出、失败与中断路径）。理由逐字同 build-admin.sh：
#     .local 优先级高于 .env.production，残留会让另一实例的构建在自身守门断言通过的情况下
#     静默打进本实例的域名。方向永远是「不残留」。
trap 'rm -f "${ENV_LOCAL}"' EXIT INT TERM

# --- ② 守门断言：查**生效值**（刚生成的 .local）三条 ---
fail_guard() {
  echo "[FAIL] $1" >&2
  echo "       请检查 scripts/anything/config.env 的对应键后重跑" >&2
  exit 1
}
grep -q "^VITE_API_URL=https://${API_DOMAIN}[[:space:]]*$" "$ENV_LOCAL" \
  || fail_guard "${ENV_LOCAL} 的 VITE_API_URL 未等于 config.env 的 API_DOMAIN 拼出的 https 地址"
grep -q '^VITE_API_PREFIX=/api/[[:space:]]*$' "$ENV_LOCAL" \
  || fail_guard "${ENV_LOCAL} 缺少目标值 VITE_API_PREFIX=/api/"
grep -q "^VITE_STATIC_RESOURCE = https://${H5_DOMAIN}/static/mini[[:space:]]*$" "$ENV_LOCAL" \
  || fail_guard "${ENV_LOCAL} 的 VITE_STATIC_RESOURCE 未等于 config.env 的 H5_DOMAIN 拼出的完整 URL"
echo "[OK] 守门断言通过：本实例 API 域名、/api/ 前缀与静态资源完整 URL 已写入生效配置"

# --- ③ 前置检查：npm 可用 + 锁文件安装 + 生产构建（仅用既有 npm script 名，输出原样透传） ---
require_cmd npm "请先安装 Node.js（见 scripts/anything/README.md 前端发布章节）"

cd "$APP_DIR"
npm ci
npm run build:h5

# --- ④ 产物断言：入口非空 + 产物 js 命中**本实例** API 域名 ---
cd "$REPO_ROOT"
[ -s "${APP_DIR}/dist/build/h5/index.html" ] \
  || { echo "[FAIL] 产物 ${APP_DIR}/dist/build/h5/index.html 不存在或为空——构建异常" >&2; exit 1; }
if ! grep -rq --include='*.js' "${API_DOMAIN}" "${APP_DIR}/dist/build/h5"; then
  echo "[FAIL] 产物 js 中未命中本实例 API 域名——API 地址未注入，请检查 config.env 的 API_DOMAIN" >&2
  exit 1
fi
echo "[OK] 产物验证通过：dist/build/h5/index.html 存在且非空；产物 js 已命中本实例 API 域名"

echo ""
echo "H5 构建完成，产物目录：${APP_DIR}/dist/build/h5/"
echo "提示：产物目录是两个实例共用的同一份（前端工程决定，改不动）——构建后请直接接着跑本套件的上传脚本，"
echo "      不要用另一个实例的上传脚本上传本次产物（一键发布脚本已把构建与上传串成配对）。"
echo "下一步：./scripts/anything/oss-upload.sh h5（或一键：./scripts/anything/deploy-h5.sh）"
