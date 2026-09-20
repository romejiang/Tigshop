#!/usr/bin/env bash
# FastShop PHP 成品镜像本机构建 + SSH 流传输（Phase 2 新增资产）
# 依据：服务器访问 Debian 源/pecl.php.net 极慢（10-up.sh 构建卡死实证）+ docker/php/Dockerfile 扩展层必需（裸 php:8.3-fpm 过不了向导 step2）
# 执行位置：【本机 Mac】；幂等：镜像层缓存，重跑仅构建/传输差异层；回滚：服务器 docker rmi 同名镜像
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# --- 本地便捷配置（仓库根 .env.local：gitignore 的 *.local 与 rsync 的 .env* 双重排除，不入 git、不上服务器） ---
# 一次写好 SERVER_HOST / DEPLOY_USER 即免去每次 export；已显式设置的环境变量优先，文件仅填补未设置项
ENV_LOCAL="${SCRIPT_DIR}/../.env.local"
if [ -f "$ENV_LOCAL" ]; then
  while IFS= read -r _line; do
    case "$_line" in ''|\#*) continue ;; esac
    _key="${_line%%=*}"
    if [ -n "${!_key:-}" ]; then continue; fi
    export "$_line"
  done < "$ENV_LOCAL"
  unset _line _key
fi

# --- 必需变量（D-00：脚本进 public 仓库，IP/密码/密钥一律占位不写死） ---
: "${SERVER_HOST:?必须设置 SERVER_HOST（服务器地址，见手册「代码上服务器」章节）}"
: "${DEPLOY_USER:?必须设置 DEPLOY_USER（SSH 登录用户，见手册「代码上服务器」章节）}"

# --- 镜像 tag：缺省值与 docker-compose.prod.yml / 10-up.sh / 手册四处一致，PHP_IMAGE 可覆盖同名 tag ---
IMAGE_NAME="${PHP_IMAGE:-fastshop-php:8.3-fpm-redis6.3.0}"

# --- 前置探测：本机 buildx 与对端 docker 可用，缺失即 [FAIL] 并指向手册对应章节 ---
docker buildx version >/dev/null \
  || { echo "[FAIL] 本机缺 docker buildx——请确认 Docker Desktop 已安装并运行（Phase 1 已实证 Docker Desktop 自带 buildx）"; exit 1; }
ssh -o ConnectTimeout=5 "${DEPLOY_USER}@${SERVER_HOST}" 'docker version >/dev/null' \
  || { echo "[FAIL] 服务器 docker 不可用——请先在服务器执行 scripts/server/00-preflight.sh 并按其提示处理"; exit 1; }

# --- 交叉构建：服务器是 x86_64，故在 Apple Silicon 上交叉构建 linux/amd64；--load 入本机 image store ---
docker buildx build --platform linux/amd64 -t "$IMAGE_NAME" --load ./docker/php

# --- 流传输：docker save | gzip 经 SSH 管道直传服务器 gunzip | docker load，全程不落盘中转文件 ---
docker save "$IMAGE_NAME" | gzip | ssh "${DEPLOY_USER}@${SERVER_HOST}" 'gunzip | docker load'

echo ""
echo "传输完成。请到服务器执行 docker images | grep fastshop-php 确认镜像已就位"
echo "然后继续：服务器 cd ~/fastshop，set -a; source .env.deploy; set +a 后执行 scripts/server/10-up.sh（服务器零编译起栈）"
