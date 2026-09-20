#!/usr/bin/env bash
# FastShop 服务器侧 compose 包装（Phase 2 新增资产）
# 依据：P-01 双 -f 钉死红线 + 02-03 手册第 10 章；执行位置：【服务器】
# 用法：./scripts/server/cf.sh ps | logs -f php | exec php bash | restart php queue | restart nginx
# 幂等：只透传参数给 compose，自身零副作用
# 注：任意 shell 可用（zsh 不做未加引号的变量分词——不要再用 `CF="..."; $CF xxx` 写法，会报 command not found）
set -euo pipefail

cd "${DEPLOY_ROOT:-$HOME/fastshop}"

# 任何 compose 子命令都会读取并插值 compose 文件（含 `${VAR:?}` 必需变量守卫），故先注入部署环境
if [ -f .env.deploy ]; then
  set -a; . ./.env.deploy; set +a
else
  echo "[WARN] 未找到 .env.deploy——涉及口令插值的子命令将报错（见手册第 5 章）" >&2
fi

exec docker compose -f docker-compose.yml -f docker-compose.prod.yml "$@"
