#!/usr/bin/env bash
# anything 服务器起栈（scripts/anything/ 新增资产；骨架照 scripts/server/10-up.sh）
# 执行位置：【服务器】；幂等：重跑 = 复用预构建镜像 + 重启容器 + 目录权限重申，无数据破坏
# P-01 升级形态：本实例一切 compose 操作＝`-p $INSTANCE` + 双 `-f` 三件套（CF 由 build_cf 构造）
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/anything.sh
source "${SCRIPT_DIR}/../lib/anything.sh"

# WR-04：export 兜底——缺失/未导出时 compose 插值会把宿主机 /php 静默挂进容器
export DEPLOY_ROOT="${DEPLOY_ROOT:-$HOME/anything}"
cd "$DEPLOY_ROOT"

# --- 前置检查①：project 名凭据（INSTANCE 来自 .env.deploy，缺它 -p 无从取值） ---
if [ -z "${INSTANCE:-}" ]; then
  echo "[FAIL] 必需环境变量 INSTANCE 未设置——compose 需要 -p \$INSTANCE；见手册起栈章的 .env.deploy 模板" >&2
  exit 1
fi
[ -f docker-compose.prod.yml ] || { echo "[FAIL] ${DEPLOY_ROOT} 下无 docker-compose.prod.yml——先在本机执行 ./scripts/anything/push-code.sh" >&2; exit 1; }

# --- 前置检查②：必需变量（引导：创建 DEPLOY_ROOT 内不入 git 的 .env.deploy，以 set -a; source .env.deploy; set +a 注入） ---
require_var DB_ROOT_PASSWORD "见手册起栈章 .env.deploy 模板"
require_var DB_PASSWORD "见手册起栈章 .env.deploy 模板"
require_var REDIS_PASSWORD "见手册起栈章 .env.deploy 模板"
# 镜像 tag 缺省即拒绝：compose 的 PHP_IMAGE 有 `${PHP_IMAGE:-…}` 形式的缺省回退，
# 该缺省值指向**另一个实例**的镜像 tag——缺键时起栈会静默去用另一实例的镜像
if [ -z "${PHP_IMAGE:-}" ]; then
  echo "[FAIL] 必需环境变量 PHP_IMAGE 未设置——缺省时 compose 会回落到另一实例的镜像 tag，必须显式给（见手册起栈章 .env.deploy 模板）" >&2
  exit 1
fi

build_cf

# --- 前置检查③：project 名断言 + override 痕迹预检（本脚本是硬门，不是 preflight 的可选态） ---
# 顺序固定：先判 project 名等于 $INSTANCE，再判无 override 痕迹；两条都过才继续。
# 注：先捕获再判定，**绝不用 `$CF config | grep`**——pipefail 下 grep 命中即退、上游收 SIGPIPE 被杀，
#     管道判失败会让本预检误报「override 混入」而拒绝起栈（upstream UAT 实证，与 cdn-refresh 同因）
CF_RENDER=$($CF config 2>/dev/null || true)
PROJ=$(printf '%s\n' "$CF_RENDER" | sed -n 's/^name:[[:space:]]*//p' | head -1)
if [ "$PROJ" != "$INSTANCE" ]; then
  echo "[FAIL] project 名断言失败：config 解析出 name=${PROJ:-（未出现）}，期望 ${INSTANCE}——-p 未生效或 Compose 版本行为变化，见手册首跑验证章" >&2
  exit 1
fi
if printf '%s' "$CF_RENDER" | grep -Eq 'zz-dev\.ini|"3307"|"6380"|:3307:3306|:6380:6379'; then
  echo "[FAIL] 检出本地开发 override 痕迹（3307/6380 端口或 zz-dev.ini），override 混入，停止起栈" >&2
  exit 1
fi
echo "[ OK ] -p + 双 -f 钉死生效（project 名 = ${INSTANCE}，override 未混入）"

# --- 镜像门（服务器零编译）：tag 非空（上面 require_var 已守）且本地镜像库确有该 tag ---
if [ "${ANYTHING_FORCE_BUILD:-}" = "1" ]; then
  echo "[WARN] ANYTHING_FORCE_BUILD=1——回退服务器本地构建（要求已配 registry mirror/加速器，见手册故障排查附录）"
  $CF up -d --build
elif docker image inspect "$PHP_IMAGE" >/dev/null 2>&1; then
  echo "[ OK ] 预构建镜像 ${PHP_IMAGE} 已存在——服务器零编译起栈"
  $CF up -d
else
  echo "[FAIL] 服务器无镜像 ${PHP_IMAGE}——先在本机 Mac 执行 ./scripts/anything/build-image.sh 构建并传输（服务器零编译；确有 registry mirror/加速器的环境可用 ANYTHING_FORCE_BUILD=1 回退服务器本地构建）" >&2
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
# Linux bind mount 无 macOS Docker Desktop 的所有权虚拟化：php-fpm 以容器 www-data（uid/gid 33）身份
# 写运行日志缓存（php/runtime）与用户上传文件（php/public/storage），首跑前必须把两目录属主交给 33:33；
# 两目录已被 push-code.sh 排除清单覆盖，chown 不影响后续代码同步。
mkdir -p php/runtime php/public/storage
sudo chown -R 33:33 php/runtime php/public/storage
echo "[ OK ] php/runtime 与 php/public/storage 已属 www-data(33:33)"

echo ""
echo "起栈完成。提示：queue 容器在 20-install.sh 完成前可能 crash-loop，属预期（安装后自愈）。"
echo "请继续执行 ./scripts/anything/server/20-install.sh"
