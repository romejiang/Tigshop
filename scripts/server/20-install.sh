#!/usr/bin/env bash
# FastShop 安装向导驱动与锁定校验（Phase 2 新增资产）
# 依据：.planning/phases/02-docker/02-RESEARCH.md Code Example C-4 + Pitfall P-03/P-08 + 02-CONTEXT.md D-13/D-17
# 执行位置：【服务器】；幂等：检测到 php/.env 或 php/install.lock 已存在即提示「已安装」并零退出，重跑安全
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/preflight.sh
source "${SCRIPT_DIR}/../lib/preflight.sh"

DEPLOY_ROOT="${DEPLOY_ROOT:-$HOME/fastshop}"
cd "$DEPLOY_ROOT"
BASE="http://127.0.0.1:${HTTP_PORT:-8080}"

# --- 前置检查①：五容器已在跑（先执行 10-up.sh） ---
running=$($CF ps --services --filter status=running 2>/dev/null || true)
for svc in nginx php queue mysql redis; do
  echo "$running" | grep -qx "$svc" || { echo "[FAIL] 容器 ${svc} 未在运行——先执行 scripts/server/10-up.sh"; exit 1; }
done
echo "[ OK ] 五容器均在运行"

# --- 前置检查②：幂等跳过（已安装则零退出，重跑安全） ---
if [ -f php/install.lock ] || [ -f php/.env ]; then
  echo "[INFO] php/.env 或 php/install.lock 已存在——已安装，幂等跳过（如需重装请先备份数据并移除两者）"
  exit 0
fi

# --- 必需变量 ---
require_var DB_PASSWORD "见手册「安装」章节 .env.deploy 模板"
require_var REDIS_PASSWORD "见手册「安装」章节 .env.deploy 模板"
require_var ADMIN_PASS "见手册「安装」章节（后台管理员初始密码，自行设定后注入）"
ADMIN_USER="${ADMIN_USER:-admin}"

# --- 安装期权限放开：向导以容器 www-data(33) 身份在 php/ 根写 install.lock，step2 硬检测 /public 与 /runtime 可写 ---
# （Linux bind mount 无所有权虚拟化，此步不可省；runtime/storage 已由 10-up.sh 递归处理）
sudo chown 33:33 php php/public
echo "[ OK ] 安装期权限放开：php 与 php/public 暂属 www-data(33:33)"

# --- 容器内可写性自检（必须显式 --user www-data：exec 默认 root 会经 CAP_DAC_OVERRIDE 绕过权限位使自检恒真） ---
$CF exec -T --user www-data php test -w /var/www/html         || { echo "[FAIL] 容器内 www-data 对 /var/www/html 不可写——见手册「起栈」章权限段"; exit 1; }
$CF exec -T --user www-data php test -w /var/www/html/runtime || { echo "[FAIL] 容器内 www-data 对 /var/www/html/runtime 不可写——见手册「起栈」章权限段"; exit 1; }
$CF exec -T --user www-data php test -w /var/www/html/public  || { echo "[FAIL] 容器内 www-data 对 /var/www/html/public 不可写——见手册「起栈」章权限段"; exit 1; }
echo "[ OK ] 容器内三目录 www-data 可写性自检通过"

# --- 向导驱动：step1 协议页 ---
step1_out=$(curl -sf --max-time 30 "$BASE/api/install/index?step=1") || { echo "[FAIL] step1 请求失败——检查 nginx/php 容器日志"; exit 1; }
echo "$step1_out" | grep -q '"code":0' || { echo "[FAIL] step1 返回异常：${step1_out}"; exit 1; }
echo "[ OK ] step1 协议页通过"

# --- 向导驱动：step2 环境检测（17 项，含目录可写） ---
step2_out=$(curl -sf --max-time 30 "$BASE/api/install/index?step=2") || { echo "[FAIL] step2 请求失败"; exit 1; }
if echo "$step2_out" | grep -q '"status":false'; then
  echo "[FAIL] step2 环境检测存在未通过项：" >&2
  echo "$step2_out" >&2
  exit 1
fi
echo "[ OK ] step2 环境检测全过"

# --- 向导驱动：step3 JSON body 提交（字段名逐字固定，VERIFIED 自 install/index.php:376-396） ---
# dbname 恒为 tigshop（P-03 上游 str_replace 缺陷使库名不可改）；redispwd 必须与 REDIS_PASSWORD 一致（P-08）
step3_out=$(curl -sf --max-time 300 -X POST "$BASE/api/install/index?step=3" \
  -H 'Content-Type: application/json' \
  -d "{
    \"dbname\": \"tigshop\",
    \"dbhost\": \"mysql\",
    \"dbport\": \"3306\",
    \"dbuser\": \"tigshop\",
    \"dbpwd\": \"${DB_PASSWORD}\",
    \"account\": \"${ADMIN_USER}\",
    \"password\": \"${ADMIN_PASS}\",
    \"redishost\": \"redis\",
    \"redisport\": 6379,
    \"redispwd\": \"${REDIS_PASSWORD}\",
    \"redisselect\": 1
  }") || { echo "[FAIL] step3 请求失败——执行 \$CF logs php 排查"; exit 1; }
echo "$step3_out" | grep -q '"code":0' || { echo "[FAIL] step3 安装返回异常：${step3_out}"; exit 1; }
echo "[ OK ] step3 安装完成（pure.sql 导入，管理员账号 ${ADMIN_USER}）"

# --- 完成与收口（顺序固定，不可调换） ---
# ① 收回安装期放开的两个目录属主（runtime/storage 保持 33:33 不动——运行期写入需要）
sudo chown "$USER:$USER" php php/public
echo "[ OK ] php 与 php/public 属主已收回当前用户（runtime/storage 保持 33:33）"
# ② install.lock 双保险（D-17）：向导正常会自写；缺失则以当前用户身份补锁（收回后 php/ 属当前用户，可写）
[ -f php/install.lock ] || echo "manual install" > php/install.lock
echo "[ OK ] install.lock 存在（向导自写或脚本补锁）"
# ③ P-08：.env 的 REDIS 口令行非空
grep -q "^PASSWORD =.\+" php/.env || { echo "[FAIL] P-08：php/.env 的 REDIS PASSWORD 行为空——排查向导 redispwd 传参与 REDIS_PASSWORD 注入"; exit 1; }
echo "[ OK ] php/.env REDIS 口令行非空（P-08）"
# ④ D-17：APP_DEBUG=false
grep -q "^DEBUG = false" php/.env || { echo "[FAIL] php/.env 的 DEBUG 非 false（D-17 红线）——排查 .example.env 模板"; exit 1; }
echo "[ OK ] php/.env DEBUG = false（D-17）"

echo ""
echo "安装完成并已锁定。请继续执行 scripts/server/30-verify.sh"
