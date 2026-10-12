#!/usr/bin/env bash
# anything 服务器端代码一键更新：rsync 推代码 → 重启 php/queue 生效（scripts/anything/ 新增资产）
# 骨架照 scripts/deploy-server.sh；执行位置：【本机 Mac】；幂等：增量同步 + 重启，可重复执行无数据面影响
# 回滚：git 检出旧版本后重跑本脚本
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# shellcheck source=lib/anything.sh
source "${SCRIPT_DIR}/lib/anything.sh"
load_config "${SCRIPT_DIR}"

require_var SERVER_HOST "见 scripts/anything/config.env（服务器公网地址或 SSH 别名）"
require_var DEPLOY_USER "见 scripts/anything/config.env（SSH 登录用户）"

echo "===== anything 服务器端一键更新：推送代码 → 重启 php/queue ====="

echo "--- [1/2] rsync 增量推送（含 nginx 片段渲染与单独推送，见 push-code.sh） ---"
"$SCRIPT_DIR/push-code.sh" "$@"

echo "--- [2/2] 服务器重启 php/queue（opcache 不查时间戳，须重启才加载新代码） ---"
# 只重启 php/queue 两个应用运行时容器：不碰 nginx/mysql/redis，无数据面影响。
# 必须先 source .env.deploy：非交互 ssh 会话不加载该文件，缺 DB_*/REDIS_PASSWORD/INSTANCE 时
# compose 插值会直接报「required variable missing」而失败（UAT 实证）。
# -p "$INSTANCE" 与双 -f 三件套在此手工写下（远端 shell 不经本套件库，避免把本机库推上服务器）。
# ~ 由远端 shell 展开，与 push-code 的 rsync 目标约定一致。
REMOTE_SCRIPT="set -e
cd ${DEPLOY_ROOT}
test -f .env.deploy || { echo '[FAIL] 服务器缺 .env.deploy——见本套件手册第 5 章'; exit 1; }
set -a; . ./.env.deploy; set +a
docker compose -p \"\$INSTANCE\" -f docker-compose.yml -f docker-compose.prod.yml restart php queue"
ssh -o ConnectTimeout=5 "${DEPLOY_USER}@${SERVER_HOST}" "$REMOTE_SCRIPT"

echo ""
echo "服务器端更新完成。验证（探针用 GET，勿用 -I——HEAD 在 url_route_must 下渲染 500）："
echo "  curl -s https://${API_DOMAIN}/api/common/config/base | head -c 120"
echo ""
echo "提示：若本次改动含 docker/nginx 配置（如渲染版 prod.conf），另需在服务器执行："
echo "  cd ${DEPLOY_ROOT} && ./scripts/anything/server/cf.sh restart nginx"
