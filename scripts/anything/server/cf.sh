#!/usr/bin/env bash
# anything 服务器侧 compose 包装（scripts/anything/ 新增资产；骨架照 scripts/server/cf.sh）
# 执行位置：【服务器】；用法：./scripts/anything/server/cf.sh ps | logs -f php | exec php bash | restart php queue
# 幂等：只透传参数给 compose，自身零副作用
# 注：任意 shell 可用（zsh 不做未加引号的变量分词——不要再用 `CF="..."; $CF xxx` 写法，会报 command not found）
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/anything.sh
source "${SCRIPT_DIR}/../lib/anything.sh"

cd "${DEPLOY_ROOT:-$HOME/anything}"

# 任何 compose 子命令都会读取并插值 compose 文件（含 `${VAR:?}` 必需变量守卫），故先注入部署环境
if [ -f .env.deploy ]; then
  set -a; . ./.env.deploy; set +a
else
  echo "[WARN] 未找到 .env.deploy——涉及口令插值的子命令将报错（见手册第 5 章）" >&2
fi

# CF 由已注入的 INSTANCE 构造（build_cf 内置空值 [FAIL] 护栏——缺 -p 会让 project 名落到另一实例名下）
build_cf
exec $CF "$@"
