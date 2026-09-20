#!/usr/bin/env bash
# FastShop 代码上服务器（Phase 2 新增资产）
# 依据：.planning/phases/02-docker/02-RESEARCH.md Code Example C-6 + 02-CONTEXT.md D-12（rsync 直传，不依赖 GitHub 链路；可随时切换 git 流水线）
# 执行位置：【本机 Mac】；幂等：增量同步可任意重跑；回滚：git 检出旧版本后重新推送
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# --- 本地便捷配置（仓库根 .env.local：gitignore 的 *.local 与 rsync 的 .env* 双重排除，不入 git、不上服务器） ---
# 一次写好 SERVER_HOST / DEPLOY_USER 即免去每次 export；已显式设置的环境变量优先，文件仅填补未设置项
ENV_LOCAL="${SCRIPT_DIR}/../.env.local"
if [ -f "$ENV_LOCAL" ]; then
  while IFS= read -r _line; do
    case "$_line" in ''|\#*) continue ;; esac
    _key="${_line%%=*}"
    if [ -n "${!_key:-}" ]; then continue; fi
    export "$_line"
  done < "$ENV_LOCAL"
  unset _line _key
fi

# --- 必需变量（D-00：脚本进 public 仓库，IP/密码/密钥一律占位不写死） ---
: "${SERVER_HOST:?必须设置 SERVER_HOST（服务器地址，见手册「代码上服务器」章节）}"
: "${DEPLOY_USER:?必须设置 DEPLOY_USER（SSH 登录用户，见手册「代码上服务器」章节）}"
DEPLOY_ROOT="${DEPLOY_ROOT:-~/fastshop}"

# --- --dry-run 透传给 rsync 供预演 ---
DRY_RUN=""
for arg in "$@"; do
  case "$arg" in
    --dry-run|-n) DRY_RUN="--dry-run" ;;
  esac
done

# --- 前置检查：对端 rsync 与 docker 可用，缺失即指向手册 00-preflight 章节 ---
ssh -o ConnectTimeout=5 "${DEPLOY_USER}@${SERVER_HOST}" 'command -v rsync >/dev/null && docker version >/dev/null' \
  || { echo "[FAIL] 服务器缺 rsync 或 docker——请先在服务器执行 scripts/server/00-preflight.sh 并按其提示处理"; exit 1; }

# --- 主逻辑：rsync 增量直传 ---
# 排除清单逐条注释（P-07：保护服务器运行态文件；未来引入删除式同步时本清单必须原样保留，见手册说明）：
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
)
# 本版不做删除式同步：防止误删服务器运行态文件（P-07）
rsync -az --info=stats1 $DRY_RUN "${EXCLUDES[@]}" ./ "${DEPLOY_USER}@${SERVER_HOST}:${DEPLOY_ROOT}/"

echo ""
if [ -n "$DRY_RUN" ]; then
  echo "dry-run 预演完成（未实际传输）。确认清单中不含 php/.env、php/install.lock、php/runtime/、php/public/storage/ 后，去掉 --dry-run 实跑。"
else
  echo "同步完成。请继续：SSH 到服务器，进入 ${DEPLOY_ROOT} 后执行 scripts/server/10-up.sh"
fi
