#!/usr/bin/env bash
# anything PHP 成品镜像本机构建 + SSH 流传输（scripts/anything/ 新增资产；骨架照 scripts/build-image.sh）
# 执行位置：【本机 Mac】；幂等：镜像层缓存，重跑仅构建/传输差异层；回滚：服务器 docker rmi 同名镜像
#
# 为什么要在本机建：服务器访问 Debian 源/pecl.php.net 极慢（upstream 在 10-up.sh 本地构建卡死实证），
# 而 docker/php/Dockerfile 的扩展层是必需项（裸 php:8.3-fpm 过不了安装向导 step2）。
# 继承上游 Dockerfile 的事实：PHP 源码不在镜像里 COPY、靠 bind mount 进容器（见 docker/php/Dockerfile）。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
cd "$REPO_ROOT"

# shellcheck source=lib/anything.sh
source "${SCRIPT_DIR}/lib/anything.sh"
load_config "${SCRIPT_DIR}"

require_var SERVER_HOST "见 scripts/anything/config.env（服务器公网地址或 SSH 别名）"
require_var DEPLOY_USER "见 scripts/anything/config.env（SSH 登录用户）"
# 镜像 tag 只能取变量：compose 的 PHP_IMAGE 缺省回退值指向**另一个实例**的 tag，
# 本脚本不提供任何字面量缺省（缺键即拒绝，避免把另一实例的镜像名建出来）
require_var PHP_IMAGE "见 scripts/anything/config.env（成品镜像 tag，需与服务器 .env.deploy 同名）"

# --- 前置探测：本机 buildx 与对端 docker 可用，缺失即 [FAIL] 并指向本套件手册对应章节 ---
docker buildx version >/dev/null \
  || { echo "[FAIL] 本机缺 docker buildx——请确认 Docker Desktop 已安装并运行"; exit 1; }
ssh -o ConnectTimeout=5 "${DEPLOY_USER}@${SERVER_HOST}" 'docker version >/dev/null' \
  || { echo "[FAIL] 服务器 docker 不可用——请先在服务器执行 scripts/anything/server/00-preflight.sh 并按其提示处理" >&2; exit 1; }

# --- 交叉构建：服务器是 x86_64，故在 Apple Silicon 上交叉构建 linux/amd64；--load 入本机 image store ---
docker buildx build --platform linux/amd64 -t "$PHP_IMAGE" --load ./docker/php

# --- 流传输：docker save | gzip 经 SSH 管道直传服务器 gunzip | docker load，全程不落盘中转文件 ---
docker save "$PHP_IMAGE" | gzip | ssh "${DEPLOY_USER}@${SERVER_HOST}" 'gunzip | docker load'

echo ""
echo "传输完成。请到服务器执行 docker images | grep \"${PHP_IMAGE}\" 确认镜像已就位"
echo "然后继续：服务器 cd ${DEPLOY_ROOT}，set -a; source .env.deploy; set +a 后执行 ./scripts/anything/server/10-up.sh（服务器零编译起栈）"
