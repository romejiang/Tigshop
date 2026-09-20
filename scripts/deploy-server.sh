#!/usr/bin/env bash
# FastShop 服务器端代码一键更新：rsync 推代码 → 重启 php/queue 生效（Phase 2 新增资产）
# 依据：02-CONTEXT.md D-12/D-19 + 02-03 手册第 4/10 章
# 执行位置：【本机 Mac】；幂等：增量同步 + 重启，可重复执行无数据面影响
# 回滚：git 检出旧版本后重跑本脚本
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

# --- 必需变量（与 push-code.sh 同口径；D-00：脚本进 public 仓库，一律占位不写死） ---
: "${SERVER_HOST:?必须设置 SERVER_HOST（服务器地址，见手册「代码上服务器」章节）}"
: "${DEPLOY_USER:?必须设置 DEPLOY_USER（SSH 登录用户，见手册「代码上服务器」章节）}"
DEPLOY_ROOT="${DEPLOY_ROOT:-~/fastshop}"

echo "===== 服务器端一键更新：推送代码 → 重启 php/queue ====="

echo "--- [1/2] rsync 增量推送（排除运行态文件，见 push-code.sh） ---"
"$SCRIPT_DIR/push-code.sh"

echo "--- [2/2] 服务器重启 php/queue（opcache 不查时间戳，须重启才加载新代码） ---"
# 只重启 php/queue 两个应用运行时容器：不碰 nginx/mysql/redis，无数据面影响。
# 必须先 source .env.deploy：非交互 ssh 会话不加载该文件，缺 DB_*/REDIS_PASSWORD/DEPLOY_ROOT 时
# compose 插值会直接报「required variable missing」而失败（UAT 实证）。
# ~ 由远端 shell 展开，与 push-code 的 rsync 目标约定一致。
REMOTE_SCRIPT="set -e
cd ${DEPLOY_ROOT}
test -f .env.deploy || { echo '[FAIL] 服务器缺 .env.deploy——见手册第 5 章'; exit 1; }
set -a; . ./.env.deploy; set +a
docker compose -f docker-compose.yml -f docker-compose.prod.yml restart php queue"
ssh -o ConnectTimeout=5 "${DEPLOY_USER}@${SERVER_HOST}" "$REMOTE_SCRIPT"

echo ""
echo "服务器端更新完成。验证（探针用 GET，勿用 -I——HEAD 在 url_route_must 下渲染 500）："
echo "  curl -s https://api.shop.everythingisnumber.cn/api/common/config/base | head -c 120"
echo ""
echo "提示：若本次改动含 docker/nginx 配置文件（如 prod.conf），另需在服务器执行："
echo "  CF=\"docker compose -f docker-compose.yml -f docker-compose.prod.yml\"; \$CF restart nginx（手册第 10 章）"
