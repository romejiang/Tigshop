#!/usr/bin/env bash
# FastShop 服务器起栈（Phase 2 新增资产）
# 依据：.planning/phases/02-docker/02-RESEARCH.md Pattern 1 + Pitfall P-01 + 02-CONTEXT.md D-04/D-19
# 执行位置：【服务器】；幂等：重跑 = 复用预构建镜像 + 重启容器 + 目录权限重申，无数据破坏
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/preflight.sh
source "${SCRIPT_DIR}/../lib/preflight.sh"

# WR-04：export 兜底——缺失/未导出时 compose 插值会把宿主机 /php 静默挂进容器
export DEPLOY_ROOT="${DEPLOY_ROOT:-$HOME/fastshop}"
cd "$DEPLOY_ROOT"

# --- 必需变量（引导：创建 DEPLOY_ROOT 内不入 git 的 .env.deploy，以 set -a; source .env.deploy; set +a 注入，手册「起栈」章节给模板） ---
require_var DB_ROOT_PASSWORD "见手册「起栈」章节 .env.deploy 模板"
require_var DB_PASSWORD "见手册「起栈」章节 .env.deploy 模板"
require_var REDIS_PASSWORD "见手册「起栈」章节 .env.deploy 模板"

# --- 前置检查 ---
[ -f docker-compose.prod.yml ] || { echo "[FAIL] ${DEPLOY_ROOT} 下无 docker-compose.prod.yml——先在本机执行 scripts/push-code.sh"; exit 1; }

# P-01 防护：config 预检，检出本地开发 override 痕迹即拒绝起栈
# IN-06：端口模式用带引号/冒号的映射形态（"3307"/"6380"/:3307:3306/:6380:6379），
# base64 口令字符集不含 " 和 :，不会误伤口令中碰巧出现的数字子串
# 注：不用 `$CF config | grep`（pipefail 下 grep 命中即退、上游收 SIGPIPE 被杀，管道判失败
# 会让本预检误报「override 混入」而拒绝起栈——与 cdn-refresh 同因，UAT 实证类问题）——先捕获再判定
CF_RENDER=$($CF config 2>/dev/null || true)
if printf '%s' "$CF_RENDER" | grep -Eq 'zz-dev\.ini|"3307"|"6380"|:3307:3306|:6380:6379'; then
  echo "[FAIL] 检出本地开发 override 痕迹（3307/6380 端口或 zz-dev.ini），override 混入，停止起栈" >&2
  exit 1
fi
echo "[ OK ] override 未混入（P-01 预检通过，双 -f 钉死生效）"

# --- 起栈（双 -f 钉死；服务器零编译——镜像存在性门，缺失即拒绝并指向本机 build-image.sh） ---
PHP_IMAGE="${PHP_IMAGE:-fastshop-php:8.3-fpm-redis6.3.0}"
if [ "${FASTSHOP_FORCE_BUILD:-}" = "1" ]; then
  echo "[WARN] FASTSHOP_FORCE_BUILD=1——回退服务器本地构建（要求已配 registry mirror/加速器，见手册故障排查附录）"
  $CF up -d --build
elif docker image inspect "$PHP_IMAGE" >/dev/null 2>&1; then
  echo "[ OK ] 预构建镜像 ${PHP_IMAGE} 已存在——服务器零编译起栈"
  $CF up -d
else
  echo "[FAIL] 服务器无镜像 ${PHP_IMAGE}——先在本机 Mac 执行 scripts/build-image.sh 构建并传输（确有 registry mirror/加速器的环境可 FASTSHOP_FORCE_BUILD=1 回退服务器本地构建）" >&2
  exit 1
fi

# --- 轮询 mysql healthy（最多 90 秒） ---
echo "等待 mysql healthy（最多 90 秒）..."
mysql_ok=""
for _ in $(seq 1 30); do
  cid=$($CF ps -q mysql 2>/dev/null || true)
  status=$(docker inspect --format '{{.State.Health.Status}}' "$cid" 2>/dev/null || echo "missing")
  if [ "$status" = "healthy" ]; then mysql_ok=1; break; fi
  sleep 3
done
[ -n "$mysql_ok" ] || { echo "[FAIL] mysql 90 秒内未 healthy——执行 \$CF logs mysql 排查"; exit 1; }
echo "[ OK ] mysql healthy"

# --- 五容器状态 ---
$CF ps

# --- 运行目录与权限准备 ---
# Linux bind mount 无 macOS Docker Desktop 的所有权虚拟化：php-fpm 以容器 www-data（uid/gid 33，本机容器实测）
# 身份写 runtime 日志缓存与 storage 上传文件，首跑前必须把两目录属主交给 33:33；
# 两目录已被 push-code.sh 排除清单覆盖，chown 不影响后续代码同步。
mkdir -p php/runtime php/public/storage
sudo chown -R 33:33 php/runtime php/public/storage
echo "[ OK ] php/runtime 与 php/public/storage 已属 www-data(33:33)"

echo ""
echo "起栈完成。提示：queue 容器在 20-install.sh 完成前可能 crash-loop，属预期（Phase 1 已实证安装后自愈）。"
echo "请继续执行 scripts/server/20-install.sh"
