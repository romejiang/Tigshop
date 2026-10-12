#!/usr/bin/env bash
# anything 部署结果八项只读验证（scripts/anything/ 新增资产；前七项骨架照 scripts/server/30-verify.sh）
# 执行位置：【服务器】；纯只读探针，无任何写操作；幂等：可任意重跑
# 与 fastshop 版的差异：第七项之外**新增第八项渲染标记门**（守「仓库里那份冻结版把渲染版覆盖回去」
#   这一静默故障——症状是前端跨域全拦、极难定位）；七条里的管道判据一律改成「先捕获再 printf 判定」。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/anything.sh
source "${SCRIPT_DIR}/../lib/anything.sh"

# WR-04：export 兜底——compose 插值依赖环境变量可见性
export DEPLOY_ROOT="${DEPLOY_ROOT:-$HOME/anything}"
# INSTANCE 是第八项渲染标记门与容器名前缀的取值来源（build_cf 内置空值 [FAIL]）
if [ -z "${INSTANCE:-}" ]; then
  echo "[FAIL] 必需环境变量 INSTANCE 未设置——见手册第 5 章 .env.deploy（渲染标记门与容器名前缀都依赖它）" >&2
  exit 1
fi
cd "$DEPLOY_ROOT"
build_cf
BASE="http://127.0.0.1:${HTTP_PORT:-8080}"

FAILED=0
pass() { echo "[PASS] $1"; }
fail() { echo "[FAIL] $1"; FAILED=1; }

# ① 五容器 running
running=$($CF ps --services --filter status=running 2>/dev/null || true)
for svc in nginx php queue mysql redis; do
  if printf '%s\n' "$running" | grep -qx "$svc"; then
    pass "容器 ${svc} running"
  else
    fail "容器 ${svc} 非 running（\$CF ps 查看状态）"
  fi
done

# ② shop API 探针
# 注：不用 `curl ... | grep -q`（pipefail 下 grep 命中即退 SIGPIPE 上游致误报——upstream 同因 sweep）
base_resp=$(curl -s --max-time 10 "$BASE/api/common/config/base" || true)
if printf '%s' "$base_resp" | grep -q '"code":0'; then
  pass "shop API /api/common/config/base 返回 code:0"
else
  fail "shop API /api/common/config/base 探针异常（\$CF logs nginx php 排查）"
fi

# ③ 安装向导重访守卫（install.lock 生效）
# 注：向导 returnJson 经 json_encode 默认把中文转义为 \uXXXX——直接 grep 中文字面量永不命中（UAT 实证）。
# 改用 ASCII 判据：守卫路径是唯一返回 "code":0 且 "errcode":-1 的分支，其余错误分支均为 code:1/errcode:1
resp=$(curl -s --max-time 10 "$BASE/api/install/index?step=1" || true)
if printf '%s' "$resp" | grep -q '"errcode":-1'; then
  pass "安装向导重访返回已安装（install.lock 守卫生效，errcode:-1）"
else
  fail "安装向导重访未返回已安装——install.lock 守卫失效，检查 php/install.lock（原始响应：${resp}）"
fi

# ④ install 物理路径 404（渲染版 prod.conf 的 ^~ /install 生效）
code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 "$BASE/install/index.php" || echo "000")
if [ "$code" = "404" ]; then
  pass "/install/index.php 返回 404（prod.conf ^~ /install 生效）"
else
  fail "/install/index.php 返回 HTTP ${code}（期望 404）——prod.conf 的 ^~ /install 段未生效"
fi

# ⑤ redis 认证连通
if [ -z "${REDIS_PASSWORD:-}" ]; then
  fail "REDIS_PASSWORD 未注入，无法执行 redis 认证探针（set -a; source .env.deploy; set +a 后重跑）"
else
  # 注：不用 `$CF exec ... | grep -q`（pipefail 下 grep 命中即退 SIGPIPE 上游致误报——upstream 同因 sweep）
  pong=$($CF exec -T redis redis-cli -a "$REDIS_PASSWORD" ping 2>/dev/null || true)
  if printf '%s' "$pong" | grep -q PONG; then
    pass "redis-cli 认证 ping 得 PONG"
  else
    fail "redis 认证 ping 失败——REDIS_PASSWORD 与容器 requirepass 不一致"
  fi
fi

# ⑥ mysql 表计数 > 100（pure.sql 基线 167 张表）
# WR-05：命令替换在 set -e + pipefail 下，mysql 失败会让脚本无声猝死——尾部 || true 兜底，失败落入下方 FAIL 分支
if [ -z "${DB_PASSWORD:-}" ]; then
  fail "DB_PASSWORD 未注入，无法执行 mysql 表计数探针"
else
  tables=$($CF exec -T mysql mysql -N -utigshop -p"$DB_PASSWORD" tigshop -e "SHOW TABLES;" 2>/dev/null | wc -l | tr -d ' ' || true)
  if [ "${tables:-0}" -gt 100 ] 2>/dev/null; then
    pass "mysql tigshop 库表计数 ${tables} > 100（pure.sql 167 张基线）"
  else
    fail "mysql 表计数 ${tables:-0} ≤ 100——向导导入不完整，执行 \$CF logs php 排查 step3"
  fi
fi

# ⑦ queue 容器日志抽查（只读）
echo "[INFO] ⑦ queue 容器日志尾部（请目测确认无持续报错）："
$CF logs --tail 20 queue 2>&1 || true
echo "[INFO] 超时关单端到端观察法：后台把超时未支付自动取消设 1 分钟 → H5 下单不支付 → 观察本容器日志 OrderCancelJob 消费与订单状态流转"

# ⑧ 渲染标记门（本套件新增）：docker/nginx/prod.conf 首行必须含 push-code.sh 写下的渲染标记。
# 守的是「仓库里那份冻结版把渲染版覆盖回去」这一**静默故障**：症状是 anything 前端跨域全拦
#（CORS 白名单写的是另一实例的域名），而接口本身正常，极难定位。渲染标记是唯一可信证据。
if [ -f docker/nginx/prod.conf ]; then
  rendered_head=$(head -1 docker/nginx/prod.conf || true)
  if printf '%s\n' "$rendered_head" | grep -q "^# rendered by scripts/anything/push-code.sh for instance ${INSTANCE}$"; then
    pass "docker/nginx/prod.conf 是 push-code.sh 的渲染产物（渲染标记在场，CORS 白名单为本实例域名）"
  else
    fail "docker/nginx/prod.conf 首行不是本实例的渲染标记（实测：${rendered_head}）——很可能被仓库里那份覆盖回去了，重跑 ./scripts/anything/push-code.sh 并重启 nginx"
  fi
else
  fail "docker/nginx/prod.conf 不存在——先跑 ./scripts/anything/push-code.sh"
fi

echo ""
if [ "$FAILED" -ne 0 ]; then
  echo "验证未全部通过——按上述 [FAIL] 项排查后重跑本脚本"
  exit 1
fi
echo "八项验证全部 PASS——后端链路就绪，可继续手册第 8 章：Caddy drop-in 上线（公网开放，最后一步）"
