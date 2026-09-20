#!/usr/bin/env bash
# FastShop 前端产物 OSS 上传（Phase 2 新增资产）
# 依据：.planning/phases/02-docker/02-RESEARCH.md Code Example C-5 中段 + 02-CONTEXT.md D-08/D-09/D-15
# 执行位置：【本机 Mac】；幂等：-u 增量同步，重跑仅传差异，无累积副作用；回滚：OSS 控制台回退或重新上传旧产物
set -euo pipefail

# 提醒（P-09）：两个 bucket 的静态网站托管四项配置属控制台一次性操作——默认首页 index.html、
# 默认 404 页 index.html、错误文档响应码 200、子目录首页不开通；未配置前 SPA 深链刷新会 404。
# 逐条步骤见 scripts/README.md OSS 章节（02-03 手册）。
#
# D-15 红线：本脚本命令行不出现任何凭证参数。ossutil v1 不支持多 profile 且本机 ~/.ossutilconfig
# 属其他项目账号——本项目凭证走仓库根 .env.oss（gitignored + rsync 的 .env* 排除规则覆盖），
# 运行时物化为 600 权限临时 ossutil 配置，经 `-c`（只传路径）使用，退出即清理。

# --- 定位仓库根（脚本可从任意目录调用） ---
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

# --- 前置检查一：ossutil64 可执行（PATH 或 ~/bin/ossutil64 均探测） ---
OSSUTIL=""
if command -v ossutil64 >/dev/null 2>&1; then
  OSSUTIL="ossutil64"
elif [ -x "$HOME/bin/ossutil64" ]; then
  OSSUTIL="$HOME/bin/ossutil64"
else
  echo "[FAIL] 缺少 ossutil64——请按 scripts/README.md 前端发布章节安装（D-15）" >&2
  exit 1
fi

# --- 前置检查二：项目 OSS 凭证文件 .env.oss（仓库根；gitignored + rsync 排除） ---
# 本机 ~/.ossutilconfig 属其他项目账号且 ossutil v1 不支持多 profile（UAT 实证：用它上传报跨账号 403）
OSS_ENV_FILE="${OSS_ENV_FILE:-${REPO_ROOT}/.env.oss}"
[ -f "$OSS_ENV_FILE" ] \
  || { echo "[FAIL] 项目 OSS 凭证文件 ${OSS_ENV_FILE} 不存在——请按 scripts/README.md 第 1.4 节创建（OSS_ENDPOINT / OSS_ACCESS_KEY_ID / OSS_ACCESS_KEY_SECRET）" >&2; exit 1; }
# shellcheck disable=SC1090
set -a; source "$OSS_ENV_FILE"; set +a
if [ -z "${OSS_ACCESS_KEY_ID:-}" ] || [ -z "${OSS_ACCESS_KEY_SECRET:-}" ]; then
  echo "[FAIL] ${OSS_ENV_FILE} 缺少 OSS_ACCESS_KEY_ID 或 OSS_ACCESS_KEY_SECRET" >&2
  exit 1
fi
OSS_ENDPOINT="${OSS_ENDPOINT:-oss-cn-beijing.aliyuncs.com}"

# 物化 600 权限临时 ossutil 配置（格式＝ ossutil v1.7.13 config 命令自身产出，四键逐字），退出即清理
OSSUTIL_CFG=$(mktemp "${TMPDIR:-/tmp}/fastshop-ossutil.XXXXXX")
chmod 600 "$OSSUTIL_CFG"
trap 'rm -f "$OSSUTIL_CFG"' EXIT
cat > "$OSSUTIL_CFG" <<EOF
[Credentials]
language=CH
endpoint=${OSS_ENDPOINT}
accessKeyID=${OSS_ACCESS_KEY_ID}
accessKeySecret=${OSS_ACCESS_KEY_SECRET}
EOF

# --- 前置检查三：两个产物目录存在且入口文件非空（缺失即提示先跑构建脚本） ---
[ -d "view/Tigshop-Admin/admin-dist" ] \
  || { echo "[FAIL] 产物目录 view/Tigshop-Admin/admin-dist/ 不存在——请先执行 ./scripts/build-admin.sh" >&2; exit 1; }
[ -s "view/Tigshop-Admin/admin-dist/index.html" ] \
  || { echo "[FAIL] view/Tigshop-Admin/admin-dist/index.html 缺失或为空——请重新执行 ./scripts/build-admin.sh" >&2; exit 1; }
[ -d "view/Tigshop-Uniapp/dist/build/h5" ] \
  || { echo "[FAIL] 产物目录 view/Tigshop-Uniapp/dist/build/h5/ 不存在——请先执行 ./scripts/build-h5.sh" >&2; exit 1; }
[ -s "view/Tigshop-Uniapp/dist/build/h5/index.html" ] \
  || { echo "[FAIL] view/Tigshop-Uniapp/dist/build/h5/index.html 缺失或为空——请重新执行 ./scripts/build-h5.sh" >&2; exit 1; }
echo "[OK] 前置检查通过：ossutil64 / .env.oss 凭证 / 双产物目录齐备"

# --- 主逻辑：增量同步到两个既定 bucket（-r 递归、-u 增量、-f 免确认；v1.7.13 已核实参数） ---
echo "--- 上传 Admin 产物 → oss://admin-shop-yang/ （D-09） ---"
"$OSSUTIL" -c "$OSSUTIL_CFG" cp -r -u -f view/Tigshop-Admin/admin-dist/ oss://admin-shop-yang/
echo "--- 上传 H5 产物 → oss://h5-shop-yang/ （D-08） ---"
"$OSSUTIL" -c "$OSSUTIL_CFG" cp -r -u -f view/Tigshop-Uniapp/dist/build/h5/ oss://h5-shop-yang/

# --- 验证：抽查两个 bucket 的 index.html 对象存在 ---
echo "--- 抽查 index.html 对象存在性 ---"
"$OSSUTIL" -c "$OSSUTIL_CFG" ls oss://admin-shop-yang/index.html
"$OSSUTIL" -c "$OSSUTIL_CFG" ls oss://h5-shop-yang/index.html

echo ""
echo "OSS 上传完成。下一步：执行 ./scripts/cdn-refresh.sh 刷新两个 CDN 加速域名缓存"
