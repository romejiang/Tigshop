#!/usr/bin/env bash
# anything 安装向导驱动与锁定收口（scripts/anything/ 新增资产；骨架照 scripts/server/20-install.sh）
# 执行位置：【服务器】；幂等：检测到 php/.env 或 php/install.lock 已存在即提示「已安装」并零退出，重跑安全
# 与 fastshop 版的差异仅三处：DEPLOY_ROOT 兜底值；step3 临时文件名前缀带实例名（两实例同机时避免撞名）；
#   前置四容器清单与自愈提示语的路径措辞。全部收口校验逐条继承（安装期权限放开/三条可写性自检/
#   step2 门禁放行 swoole/step3 JSON/收回属主/install.lock 双保险/CR 归一化后的 .env 三处校验/queue 自愈）。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/anything.sh
source "${SCRIPT_DIR}/../lib/anything.sh"

# WR-04：export 兜底——缺失时 compose 插值会静默把宿主机 /php 挂进容器
export DEPLOY_ROOT="${DEPLOY_ROOT:-$HOME/anything}"
cd "$DEPLOY_ROOT"
build_cf
BASE="http://127.0.0.1:${HTTP_PORT:-8080}"

# --- 前置检查①：安装所需四容器已在跑（先执行 10-up.sh） ---
# queue 不纳入必检：安装完成前无 php/.env，queue:listen 启动即败、在 restart 策略下 crash-loop 属预期；
# 安装完成后由本脚本末尾 restart queue 确定性自愈（upstream UAT 实证：把 queue 计入必检会让全新安装卡死）
running=$($CF ps --services --filter status=running 2>/dev/null || true)
for svc in nginx php mysql redis; do
  printf '%s\n' "$running" | grep -qx "$svc" || { echo "[FAIL] 容器 ${svc} 未在运行——先执行 ./scripts/anything/server/10-up.sh" >&2; exit 1; }
done
echo "[ OK ] 安装所需四容器（nginx/php/mysql/redis）均在运行"

# --- 前置检查②：幂等跳过（已安装则零退出，重跑安全） ---
if [ -f php/install.lock ] || [ -f php/.env ]; then
  echo "[INFO] php/.env 或 php/install.lock 已存在——已安装，幂等跳过（如需重装请先备份数据并移除两者）"
  exit 0
fi

# --- 必需变量 ---
require_var DB_PASSWORD "见手册安装章 .env.deploy 模板"
require_var REDIS_PASSWORD "见手册安装章 .env.deploy 模板"
require_var ADMIN_PASS "见手册安装章（后台管理员初始密码，自行设定后注入）"
ADMIN_USER="${ADMIN_USER:-admin}"

# --- 安装期权限放开：向导以容器 www-data(33) 身份在 php/ 根写 install.lock，step2 硬检测 /public 与 /runtime 可写 ---
# （Linux bind mount 无所有权虚拟化，此步不可省；runtime/storage 已由 10-up.sh 递归处理）
sudo chown 33:33 php php/public
echo "[ OK ] 安装期权限放开：php 与 php/public 暂属 www-data(33:33)"

# --- 容器内可写性自检（必须显式 --user www-data：exec 默认 root 会经 CAP_DAC_OVERRIDE 绕过权限位使自检恒真） ---
$CF exec -T --user www-data php test -w /var/www/html         || { echo "[FAIL] 容器内 www-data 对 /var/www/html 不可写——见手册起栈章权限段"; exit 1; }
$CF exec -T --user www-data php test -w /var/www/html/runtime || { echo "[FAIL] 容器内 www-data 对 /var/www/html/runtime 不可写——见手册起栈章权限段"; exit 1; }
$CF exec -T --user www-data php test -w /var/www/html/public  || { echo "[FAIL] 容器内 www-data 对 /var/www/html/public 不可写——见手册起栈章权限段"; exit 1; }
echo "[ OK ] 容器内三目录 www-data 可写性自检通过"

# --- 向导驱动：step1 协议页 ---
step1_out=$(curl -sf --max-time 30 "$BASE/api/install/index?step=1") || { echo "[FAIL] step1 请求失败——检查 nginx/php 容器日志"; exit 1; }
printf '%s' "$step1_out" | grep -q '"code":0' || { echo "[FAIL] step1 返回异常：${step1_out}"; exit 1; }
echo "[ OK ] step1 协议页通过"

# --- 向导驱动：step2 环境检测（17 项，含目录可写） ---
# swoole_ext 为提示项：think-swoole 仅在启用 swoole 运行时才需要，php-fpm 模式不依赖它（upstream 实证
# 本地安装同样未装且全流程走通，向导 install/index.php 无条件列出该项；step3 服务端不校验 step2）。
# 门禁只对「非 swoole_ext」的未通过项报错。
step2_out=$(curl -sf --max-time 30 "$BASE/api/install/index?step=2") || { echo "[FAIL] step2 请求失败"; exit 1; }
step2_fail=$(printf '%s' "$step2_out" | grep -o '{"name":"[^"]*","code":"[^"]*","status": *false' || true)
step2_blocking=$(printf '%s' "$step2_fail" | grep -v 'swoole_ext' || true)
if [ -n "$step2_blocking" ]; then
  echo "[FAIL] step2 环境检测存在未通过项（非 swoole）：$step2_blocking" >&2
  echo "$step2_out" >&2
  exit 1
fi
if printf '%s' "$step2_fail" | grep -q 'swoole_ext'; then
  echo "[INFO] swoole 扩展未安装（提示项：php-fpm 模式不需要 think-swoole，不受影响）"
fi
echo "[ OK ] step2 环境检测全过（swoole 提示项除外）"

# --- 向导驱动：step3 JSON body 提交（字段名逐字固定） ---
# dbname 恒为 tigshop（上游 str_replace 缺陷使库名不可改）；redispwd 必须与 REDIS_PASSWORD 一致
# WR-01 守门：口令含双引号/反斜线会破坏 JSON 结构——口令应以 openssl rand -base64 24 生成（字母数字+/=，无此两字符）
case "${DB_PASSWORD}${ADMIN_PASS}${REDIS_PASSWORD}" in
  *'"'* | *\\*)
    echo "[FAIL] 口令含双引号或反斜线，无法安全构造 step3 JSON——请用 openssl rand -base64 24 重新生成" >&2
    exit 1
    ;;
esac
# WR-02：JSON 经临时文件传递（-d @file），避免口令随 curl argv 在进程表明文暴露（step3 最长 300 秒）
# 临时文件名前缀带实例名——两个实例同机时不会互相撞名
STEP3_JSON=$(mktemp "${TMPDIR:-/tmp}/${INSTANCE}-step3.XXXXXX.json")
chmod 600 "$STEP3_JSON"
cat > "$STEP3_JSON" <<EOF
{
  "dbname": "tigshop",
  "dbhost": "mysql",
  "dbport": "3306",
  "dbuser": "tigshop",
  "dbpwd": "${DB_PASSWORD}",
  "account": "${ADMIN_USER}",
  "password": "${ADMIN_PASS}",
  "redishost": "redis",
  "redisport": 6379,
  "redispwd": "${REDIS_PASSWORD}",
  "redisselect": 1
}
EOF
step3_out=$(curl -sf --max-time 300 -X POST "$BASE/api/install/index?step=3" \
  -H 'Content-Type: application/json' \
  -d @"$STEP3_JSON") || { rm -f "$STEP3_JSON"; echo "[FAIL] step3 请求失败——执行 \$CF logs php 排查"; exit 1; }
rm -f "$STEP3_JSON"
printf '%s' "$step3_out" | grep -q '"code":0' || { echo "[FAIL] step3 安装返回异常：${step3_out}"; exit 1; }
echo "[ OK ] step3 安装完成（pure.sql 导入，管理员账号 ${ADMIN_USER}）"

# --- 完成与收口（顺序固定，不可调换） ---
# ① 收回安装期放开的两个目录属主（runtime/storage 保持 33:33 不动——运行期写入需要）
#    WR-07：$USER 在非登录 shell 可能未设置（set -u 下猝死）——用 id -un/id -gn 取实际身份
sudo chown "$(id -un):$(id -gn)" php php/public
echo "[ OK ] php 与 php/public 属主已收回当前用户（runtime/storage 保持 33:33）"
# ② install.lock 双保险：向导正常会自写；缺失则以当前用户身份补锁（收回后 php/ 属当前用户，可写）
[ -f php/install.lock ] || echo "manual install" > php/install.lock
echo "[ OK ] install.lock 存在（向导自写或脚本补锁）"
# ③ .env 的 REDIS 口令行非空
#    CR-02：向导生成的 .env 继承 .example.env 的纯 CR 行尾（全文无 \n），grep 按 \n 分行永不命中——先把 CR 归一化为 LF
tr '\r' '\n' < php/.env | grep -q "^PASSWORD =.\+" || { echo "[FAIL] php/.env 的 REDIS PASSWORD 行为空——排查向导 redispwd 传参与 REDIS_PASSWORD 注入"; exit 1; }
echo "[ OK ] php/.env REDIS 口令行非空"
# ④ APP_DEBUG=false（同 CR-02，先归一化行尾）
tr '\r' '\n' < php/.env | grep -q "^DEBUG = false" || { echo "[FAIL] php/.env 的 DEBUG 非 false——排查 .example.env 模板"; exit 1; }
echo "[ OK ] php/.env DEBUG = false"
# ⑤ .env 含 DB/Redis 口令与 JWT 密钥，向导写出为 0644 全局可读——收 600（属主为容器 www-data，需 sudo）
sudo chmod 600 php/.env
echo "[ OK ] php/.env 权限收紧为 600"
# ⑥ 安装前 crash-loop 的 queue 容器此时已能读到新生成的 .env——显式重启使其立即回到工作态
# （restart 策略本会自愈，此步为确定性收口，使随后 30-verify.sh 的「五容器 running」检查可靠变绿）
$CF restart queue
echo "[ OK ] queue 容器已重启（安装前 crash-loop 属预期，现已自愈）"

echo ""
echo "安装完成并已锁定。请继续执行 ./scripts/anything/server/30-verify.sh"
