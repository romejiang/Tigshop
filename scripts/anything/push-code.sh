#!/usr/bin/env bash
# anything 代码上服务器（scripts/anything/ 新增资产；骨架照 scripts/push-code.sh）
# 执行位置：【本机 Mac】；幂等：增量同步可任意重跑；回滚：git 检出旧版本后重新推送
#
# 红线：本脚本**不读**仓库根的 .env.local——那里是另一个实例（fastshop）的 SERVER_HOST/DEPLOY_USER，
#       读了就等于把 anything 的代码推到 fastshop 的服务器上（本套件最高危威胁 T-mn2-01 的载体）。
#       服务器地址一律来自 scripts/anything/config.env（load_config 注入，已 export 的同名变量优先）。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
cd "$REPO_ROOT"

# shellcheck source=lib/anything.sh
source "${SCRIPT_DIR}/lib/anything.sh"
load_config "${SCRIPT_DIR}"

require_var SERVER_HOST "见 scripts/anything/config.env（服务器公网地址或 SSH 别名）"
require_var DEPLOY_USER "见 scripts/anything/config.env（SSH 登录用户）"
# 两个域名先于渲染取用：占位符替换与随后的渲染断言都由它们拼出（缺失时渲染会产出空域名行）
require_var H5_DOMAIN "见 scripts/anything/config.env（H5 前端域名，CORS 白名单之一）"
require_var ADMIN_DOMAIN "见 scripts/anything/config.env（后台前端域名，CORS 白名单之一）"

# --- --dry-run 透传给 rsync 供预演（渲染与断言照常执行，仅跳过远端写入） ---
DRY_RUN=""
for arg in "$@"; do
  case "$arg" in
    --dry-run|-n) DRY_RUN="--dry-run" ;;
  esac
done

# --- 前置检查：对端 rsync 与 docker 可用，缺失即指向本套件手册的 preflight 章 ---
ssh -o ConnectTimeout=5 "${DEPLOY_USER}@${SERVER_HOST}" 'command -v rsync >/dev/null && docker version >/dev/null' \
  || { echo "[FAIL] 服务器缺 rsync 或 docker——请先在服务器执行 scripts/anything/server/00-preflight.sh 并按其提示处理" >&2; exit 1; }

# --- ① 渲染 nginx 片段（唯一手法：不改仓库里那份冻结的 docker/nginx/prod.conf） ---
# 为什么必须渲染：docker/nginx/prod.conf 的 CORS 白名单写的是**另一个实例**的两个前端域名
#（map $http_origin 只回显白名单内的 Origin，其余为空串）；anything 的服务器挂的就是这份文件，
# 不换白名单，anything 的前端跨域一律被浏览器拦死（症状像「后端坏了」）。
# 渲染规则：两个占位符（各承载完整 URL）→ 本实例的 H5/admin 完整 URL；其余逐字节不动；文件头只加一行标记。
TMPL="${SCRIPT_DIR}/templates/nginx-prod.conf.tmpl"
OUT_DIR="${SCRIPT_DIR}/out"
RENDERED="${OUT_DIR}/nginx-prod.conf"
mkdir -p "$OUT_DIR"
{
  echo "# rendered by scripts/anything/push-code.sh for instance ${INSTANCE}"
  # 占位符按**行**替换，只动 CORS 白名单那两行；其余行原样穿透
  sed -e 's|^    "@@H5_DOMAIN@@"    $http_origin;$|    "https://'"${H5_DOMAIN}"'"    $http_origin;|' \
      -e 's|^    "@@ADMIN_DOMAIN@@" $http_origin;$|    "https://'"${ADMIN_DOMAIN}"'" $http_origin;|' \
      "$TMPL"
} > "$RENDERED"

# 渲染结果断言（三条，全部为机械判据）：
if grep -q '@@' "$RENDERED"; then
  echo "[FAIL] 渲染后仍残留占位符——模板行形态已变，请核对 ${TMPL} 与 ${RENDERED}" >&2; exit 1
fi
grep -q "https://${H5_DOMAIN}" "$RENDERED" \
  || { echo "[FAIL] 渲染结果未包含 H5_DOMAIN 域名行" >&2; exit 1; }
grep -q "https://${ADMIN_DOMAIN}" "$RENDERED" \
  || { echo "[FAIL] 渲染结果未包含 ADMIN_DOMAIN 域名行" >&2; exit 1; }
# 行数归一化：macOS/BSD 的 `wc -l < file` 会给数字加**前导空格**（GNU 不会），
# 不 `tr -d ' '` 则 `[ "$a" = "$b" ]` 字符串比较在本机恒假、在服务器恒真——
# 本脚本恰恰跑在 Mac 上，实测 `expected=[79] actual=[      79]` 直接卡死部署。
_expected_lines=$(( $(wc -l < "$TMPL" | tr -d ' ') + 1 ))
_actual_lines=$(wc -l < "$RENDERED" | tr -d ' ')
[ "$_expected_lines" = "$_actual_lines" ] \
  || { echo "[FAIL] 渲染结果行数 ${_actual_lines} ≠ 模板行数+1（${_expected_lines}）——只允许加文件头一行" >&2; exit 1; }
echo "[OK] nginx 片段已渲染：${RENDERED}（模板 + 1 行文件头标记；仅两个 CORS 白名单域名被替换）"

# --- ② 主 rsync：增量直传（排除清单逐条继承 fastshop 版，另加三条本套件专有项） ---
# 排除清单逐条注释（P-07：保护服务器运行态文件；未来引入删除式同步时本清单必须原样保留）：
EXCLUDES=(
  --exclude='.git/'                 # 版本库不上服务器
  --exclude='node_modules/'         # 前端依赖；服务器不装 Node，前端在本机构建（D-14）
  --exclude='.env*'                 # 本地 .env 开头环境文件（含密钥）永不上传
  --exclude='/php/.env'             # 服务器 .env 由安装向导生成，属运行态
  --exclude='/php/install.lock'     # 安装锁，服务器运行态
  --exclude='/php/runtime/'         # 运行期日志/缓存
  --exclude='/php/public/storage/'  # 用户上传文件（商品图等），服务器数据
  --exclude='/.planning/'           # GSD 规划产物
  --exclude='/.gsd/'                # GSD 运行时产物
  --exclude='/docs/'                # 离线文档镜像，与运行无关
  --exclude='/scripts/anything/config.env'  # 本机配置不上服务器——避免服务器出现第二份互相矛盾的配置
  --exclude='/scripts/anything/out/'        # 渲染留档产物（单独推送的是 server 侧那一份）
  --exclude='/docker/nginx/prod.conf'       # **关键**：仓库里那份的 CORS 白名单是另一个实例的域名；
                                            # 少了它，每次推送都会把已渲染文件覆盖回另一实例的版本，
                                            # anything 前端被静默跨域拦死（与步骤 ① 是一对，缺一不可）
)
# 本版不做删除式同步：防止误删服务器运行态文件（P-07）
rsync -az --info=stats1 $DRY_RUN "${EXCLUDES[@]}" ./ "${DEPLOY_USER}@${SERVER_HOST}:${DEPLOY_ROOT}/"

# --- ③ 单独推送渲染结果（主 rsync 之后：目标目录此时已建好） ---
if [ -n "$DRY_RUN" ]; then
  echo "[INFO] --dry-run：跳过渲染文件单独推送（实跑时执行）。预览命令："
  echo "       rsync -az ${RENDERED} ${DEPLOY_USER}@${SERVER_HOST}:${DEPLOY_ROOT}/docker/nginx/prod.conf"
else
  rsync -az "$RENDERED" "${DEPLOY_USER}@${SERVER_HOST}:${DEPLOY_ROOT}/docker/nginx/prod.conf"
  echo "[OK] 渲染版 prod.conf 已单独推送到 ${DEPLOY_ROOT}/docker/nginx/prod.conf"
fi

echo ""
echo "本次渲染文件：${RENDERED}"
echo "CORS 白名单：https://${H5_DOMAIN} 与 https://${ADMIN_DOMAIN}"
echo "提示：服务器上那份 ${DEPLOY_ROOT}/docker/nginx/prod.conf 是**渲染产物**，不是仓库里那份；"
echo "      后续任何手工 rsync 都必须保留上面那三条本套件专有 --exclude，否则会把它覆盖回另一实例的版本。"
if [ -n "$DRY_RUN" ]; then
  echo "dry-run 预演完成（未实际传输）。确认清单中不含 php/.env、php/install.lock、php/runtime/、php/public/storage/、"
  echo "docker/nginx/prod.conf、scripts/anything/config.env 后，去掉 --dry-run 实跑。"
else
  echo "同步完成。请继续：SSH 到服务器，进入 ${DEPLOY_ROOT} 后执行 ./scripts/anything/server/10-up.sh"
fi
