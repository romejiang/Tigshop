#!/usr/bin/env bash
# FastShop 部署结果七项只读验证（Phase 2 新增资产）
# 依据：.planning/phases/02-docker/02-RESEARCH.md Code Example C-7 + Pattern 5 + 02-CONTEXT.md D-17（DEPLOY-03/DEPLOY-06 验收路径）
# 执行位置：【服务器】；纯只读探针，无任何写操作；幂等：可任意重跑
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/preflight.sh
source "${SCRIPT_DIR}/../lib/preflight.sh"

# WR-04：export 兜底——compose 插值依赖环境变量可见性
export DEPLOY_ROOT="${DEPLOY_ROOT:-$HOME/fastshop}"
cd "$DEPLOY_ROOT"
BASE="http://127.0.0.1:${HTTP_PORT:-8080}"

FAILED=0
pass() { echo "[PASS] $1"; }
fail() { echo "[FAIL] $1"; FAILED=1; }

# ① 五容器 running
running=$($CF ps --services --filter status=running 2>/dev/null || true)
for svc in nginx php queue mysql redis; do
  if echo "$running" | grep -qx "$svc"; then
    pass "容器 ${svc} running"
  else
    fail "容器 ${svc} 非 running（\$CF ps 查看状态）"
  fi
done

# ② shop API 探针（DEPLOY-06 核心可观测断言）
# 注：不用 `curl ... | grep -q`（pipefail 下 grep 命中即退 SIGPIPE 上游致误报——与 cdn-refresh 同因）
base_resp=$(curl -s --max-time 10 "$BASE/api/common/config/base" || true)
if printf '%s' "$base_resp" | grep -q '"code":0'; then
  pass "shop API /api/common/config/base 返回 code:0"
else
  fail "shop API /api/common/config/base 探针异常（\$CF logs nginx php 排查）"
fi

# ③ 安装向导重访守卫（install.lock 生效，T-10 形态）
# 注：向导 returnJson 经 json_encode 默认把中文转义为 \uXXXX——「已安装」在响应体里是 已安装，
# 直接 grep 中文字面量永不命中（UAT 实证）。改用 ASCII 判据：守卫路径是全代码唯一返回
# "code":0 且 "errcode":-1 的分支（install/index.php:32-40），其余错误分支均为 code:1/errcode:1
resp=$(curl -s --max-time 10 "$BASE/api/install/index?step=1" || true)
if echo "$resp" | grep -q '"errcode":-1'; then
  pass "安装向导重访返回已安装（install.lock 守卫生效，errcode:-1）"
else
  fail "安装向导重访未返回已安装——install.lock 守卫失效，检查 php/install.lock（原始响应：${resp}）"
fi

# ④ install 物理路径 404（prod.conf ^~ /install 生效，D-17）
code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 "$BASE/install/index.php" || echo "000")
if [ "$code" = "404" ]; then
  pass "/install/index.php 返回 404（prod.conf ^~ /install 生效，D-17）"
else
  fail "/install/index.php 返回 HTTP ${code}（期望 404）——prod.conf 的 ^~ /install 段未生效"
fi

# ⑤ redis 认证连通（IN-03 与 P-08 联动）
if [ -z "${REDIS_PASSWORD:-}" ]; then
  fail "REDIS_PASSWORD 未注入，无法执行 redis 认证探针（set -a; source .env.deploy; set +a 后重跑）"
else
  # 注：不用 `$CF exec ... | grep -q`（pipefail 下 grep 命中即退 SIGPIPE 上游致误报——与 cdn-refresh 同因）
  pong=$($CF exec -T redis redis-cli -a "$REDIS_PASSWORD" ping 2>/dev/null || true)
  if printf '%s' "$pong" | grep -q PONG; then
    pass "redis-cli 认证 ping 得 PONG（IN-03 认证链路）"
  else
    fail "redis 认证 ping 失败——REDIS_PASSWORD 与容器 requirepass 不一致"
  fi
fi

# ⑥ mysql 表计数 > 100（Phase 1 实测 pure.sql 导入 167 张表）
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

# ⑦ queue 容器日志抽查（只读；DEPLOY-03 验收路径指引）
echo "[INFO] ⑦ queue 容器日志尾部（请目测确认无持续报错）："
$CF logs --tail 20 queue 2>&1 || true
echo "[INFO] 超时关单端到端观察法见手册：后台把超时未支付自动取消设 1 分钟 → H5 下单不支付 → 观察本容器日志 OrderCancelJob 消费与订单状态流转（DEPLOY-03 验收路径）"

echo ""
if [ "$FAILED" -ne 0 ]; then
  echo "验证未全部通过——按上述 [FAIL] 项排查后重跑本脚本"
  exit 1
fi
echo "七项验证全部 PASS——后端链路就绪，可继续手册「Caddy 追加 api 反代段（公网上线）」章节"
