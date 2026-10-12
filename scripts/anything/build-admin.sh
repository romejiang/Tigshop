#!/usr/bin/env bash
# anything Admin 生产构建（scripts/anything/ 新增资产；骨架照 scripts/build-admin.sh）
# 执行位置：【本机 Mac】；幂等：npm ci 锁文件安装与 vite build 均可重复执行，无累积副作用；回滚：git 检出旧版本后重新构建
#
# 与 fastshop 版 build-admin.sh 的差异：
#   ① 取值来源＝scripts/anything/config.env（零硬编码）；本脚本不读仓库根 .env.local（属另一实例）
#   ② 不校验、不改写 view/Tigshop-Admin/.env.production（那是另一实例的线上配置），
#      改为生成 .env.production.local 覆盖本次构建，并在构建后由 trap 无条件删除
#   ③ 产物 js 正断言本实例 API 域名（该值只可能来自本次生成的 .local，见下方 trap 注释）
set -euo pipefail

# --- 定位仓库根与前端目录（脚本可从任意目录调用） ---
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$REPO_ROOT"

# --- 配置来源（本套件唯一落点；已 export 的同名环境变量优先） ---
SCRIPT_DIR="${REPO_ROOT}/scripts/anything"
# shellcheck source=lib/anything.sh
source "${SCRIPT_DIR}/lib/anything.sh"
load_config "${SCRIPT_DIR}"

APP_DIR="view/Tigshop-Admin"
ENV_LOCAL="${APP_DIR}/.env.production.local"

# --- 必需键（先于一切动作）：两条守门断言的匹配模式都由 API_DOMAIN 拼出，键缺失时模式退化为
#     空串而恒真，必须在最前面就带着键名拒绝（缺配置运行一次即非零退出的机械证据） ---
require_var API_DOMAIN "见 scripts/anything/config.env（后端 API 域名，DNS 记录类型 A → 服务器公网 IP）"

# --- ① 生成本次构建的环境覆盖文件 ---
# umask 077：该文件在构建窗口内短暂含本实例域名结构，权限收紧为 600
umask 077
cat > "$ENV_LOCAL" <<EOF
VITE_NODE_ENV = production
# 接口请求域名（本次构建注入：anything 实例）
VITE_BASE_URL=https://${API_DOMAIN}
# 接口全局业务请求后缀
VITE_REQUEST_URL_PREFIX=/adminapi
# 后台地址基础目录（留空；同时驱动 vite base 与 vue-router history base）
VITE_BASE_DIR =
VITE_SOCKET_URL =

# 是否多商户
VITE_IS_MERCHANT = 1
# 是否Pro版本
VITE_IS_PRO = 1
# 是否跨境
VITE_IS_OVERSEAS = 0
# 是否B2B
VITE_IS_B2B = 0
# 是否S2B2C
VITE_IS_VENDOR = 0
EOF

# --- trap（本脚本文档级最重要的安全动作）：无条件删除 .local，覆盖正常退出、失败与中断路径 ---
# 为什么必须删：Vite 的 .env.production.local 优先级**高于** .env.production。该文件一旦残留，
# 另一个实例（fastshop）的下一次构建会在其自身守门断言（只查 .env.production）通过的情况下
# 静默打进 anything 的 API 域名并上线——症状是另一个商城的前端指向本实例后端，极难定位。
# 方向永远是「不残留」：本套件不使用 --keep-local 之类的例外口。
trap 'rm -f "${ENV_LOCAL}"' EXIT INT TERM

# --- ② 守门断言：查**生效值**（刚生成的 .local），不是查 .env.production（那是另一实例的配置） ---
fail_guard() {
  echo "[FAIL] $1" >&2
  echo "       请检查 scripts/anything/config.env 的对应键后重跑" >&2
  exit 1
}
grep -q "^VITE_BASE_URL=https://${API_DOMAIN}[[:space:]]*$" "$ENV_LOCAL" \
  || fail_guard "${ENV_LOCAL} 的 VITE_BASE_URL 未等于 config.env 的 API_DOMAIN 拼出的 https 地址"
grep -q '^VITE_REQUEST_URL_PREFIX=/adminapi[[:space:]]*$' "$ENV_LOCAL" \
  || fail_guard "${ENV_LOCAL} 缺少目标值 VITE_REQUEST_URL_PREFIX=/adminapi"
echo "[OK] 守门断言通过：本实例 API 域名与 /adminapi 前缀已写入生效配置（T-02-10 形态）"

# --- ③ 前置检查：npm 可用 + 锁文件安装 + 生产构建（仅用既有 npm script 名，输出原样透传） ---
require_cmd npm "请先安装 Node.js（见 scripts/anything/README.md 前端发布章节）"

cd "$APP_DIR"
npm ci
npm run build

# --- ④ 产物断言：入口非空 + 产物 js 命中**本实例** API 域名 ---
# 这条同时是「.local 生效」的证明：同目录 .env.production 里写的是另一个实例的域名，
# 产物里出现本实例域名只可能来自本次生成的 .local。
cd "$REPO_ROOT"
[ -s "${APP_DIR}/admin-dist/index.html" ] \
  || { echo "[FAIL] 产物 ${APP_DIR}/admin-dist/index.html 不存在或为空——构建异常" >&2; exit 1; }
if ! grep -rq --include='*.js' "${API_DOMAIN}" "${APP_DIR}/admin-dist"; then
  echo "[FAIL] 产物 js 中未命中本实例 API 域名——API 地址未注入，请检查 config.env 的 API_DOMAIN" >&2
  exit 1
fi
echo "[OK] 产物验证通过：admin-dist/index.html 存在且非空；产物 js 已命中本实例 API 域名"

echo ""
echo "Admin 构建完成，产物目录：${APP_DIR}/admin-dist/"
echo "提示：产物目录是两个实例共用的同一份（前端工程决定，改不动）——构建后请直接接着跑本套件的上传脚本，"
echo "      不要用另一个实例的上传脚本上传本次产物（一键发布脚本已把构建与上传串成配对）。"
echo "下一步：./scripts/anything/oss-upload.sh admin（或一键：./scripts/anything/deploy-admin.sh）"
