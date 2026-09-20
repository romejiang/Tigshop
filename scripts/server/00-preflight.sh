#!/usr/bin/env bash
# FastShop 服务器环境探测（Phase 2 新增资产）
# 依据：.planning/phases/02-docker/02-RESEARCH.md §Environment Availability + Open Question O2 + 02-CONTEXT.md D-01
# 执行位置：【服务器】；纯只读探测，不改动任何系统状态；幂等：可任意重跑
# 探测基线 = D-01 已盘点服务器事实（Alibaba Cloud Linux 3 / 55G 可用磁盘 / Docker 26.1.3 / Compose v2.27.0）
set -euo pipefail

FAILED=0
say_fail() { echo "[FAIL] $1"; FAILED=1; }
say_warn() { echo "[WARN] $1"; }
say_ok()   { echo "[ OK ] $1"; }
say_info() { echo "[INFO] $1"; }

echo "===== FAIL 级检查（任一失败整体非零退出） ====="

# 1. docker 版本 ≥ 20（D-01 基线 26.1.3）
if ! command -v docker >/dev/null 2>&1; then
  say_fail "docker 未安装（D-01 基线 26.1.3）"
else
  docker_major=$(docker version --format '{{.Server.Version}}' 2>/dev/null | cut -d. -f1 || true)
  if [ -z "${docker_major:-}" ] || [ "$docker_major" -lt 20 ] 2>/dev/null; then
    say_fail "docker 版本过低或服务未运行（要求 ≥ 20，实测 ${docker_major:-不可用}）"
  else
    say_ok "docker 版本 $(docker version --format '{{.Server.Version}}') ≥ 20"
  fi
fi

# 2. compose 为 v2（D-01 基线 v2.27.0；${VAR:?} 必需变量语法依赖 Compose v2）
compose_ver=$(docker compose version --short 2>/dev/null || true)
if [ -z "$compose_ver" ]; then
  say_fail "docker compose v2 插件不可用（要求 v2，D-01 基线 v2.27.0）"
else
  say_ok "compose 版本 ${compose_ver}（v2）"
fi

# 3. 磁盘可用 ≥ 10G（D-01 基线 55G；检查当前目录所在分区）
avail_g=$(df -BG . 2>/dev/null | awk 'NR==2 {gsub(/G/,"",$4); print $4}' || true)
if [ -n "${avail_g:-}" ] && [ "$avail_g" -ge 10 ] 2>/dev/null; then
  say_ok "当前分区可用磁盘 ${avail_g}G ≥ 10G"
else
  say_fail "可用磁盘 ${avail_g:-未知}G < 10G——清理后重试"
fi

# 4. HTTP_PORT（默认 8080）未被非 fastshop 进程占用（D-04 基线：fastshop nginx 绑 127.0.0.1:$HTTP_PORT）
HTTP_PORT="${HTTP_PORT:-8080}"
if ss -ltn 2>/dev/null | awk -v port="$HTTP_PORT" '$4 ~ ":"port"$" {found=1} END {exit !found}'; then
  # 注：不用 `docker ps | grep -q .`（pipefail 下 grep 提前退出 SIGPIPE 上游致误判——与 cdn-refresh 同因）
  fastshop_nginx=$(docker ps --filter "name=fastshop-nginx" --format '{{.Names}}' 2>/dev/null || true)
  if [ -n "$fastshop_nginx" ]; then
    say_info "${HTTP_PORT} 已被 fastshop-nginx 容器占用（重跑场景，幂等通过）"
  else
    say_fail "${HTTP_PORT} 被非 fastshop 进程占用，fastshop nginx 无法绑定（D-04）：$(ss -ltnp 2>/dev/null | grep ":${HTTP_PORT}" || echo '（无权限查看进程名）')"
  fi
else
  say_ok "${HTTP_PORT} 端口空闲（D-04 基线）"
fi

# 5. rsync 存在（接收本机 push-code.sh 同步）
if command -v rsync >/dev/null 2>&1; then
  say_ok "rsync 已安装（$(rsync --version 2>/dev/null | head -1)）"
else
  say_fail "rsync 缺失——执行：sudo dnf install -y rsync"
fi

# 6. Caddy 运行探测与配置路径提取（D-02/D-05：api 子域反代与自动 HTTPS 依赖宿主机 Caddy；O2 双分支）
caddy_conf=""
if systemctl status caddy >/dev/null 2>&1; then
  say_ok "Caddy 运行中（systemd 托管）"
  caddy_conf=$(systemctl show caddy -p ExecStart 2>/dev/null | grep -oE -- '--config[= ][^ ;]+' | head -1 | sed -E 's/--config[= ]//' || true)
elif ps -o args= -C caddy >/dev/null 2>&1; then
  say_ok "Caddy 运行中（非 systemd 直管）"
  caddy_conf=$(ps -o args= -C caddy 2>/dev/null | grep -oE -- '--config[= ][^ ]+' | head -1 | sed -E 's/--config[= ]//' || true)
else
  say_fail "Caddy 未运行——api 子域反代与 HTTPS 依赖宿主机 Caddy（D-02/D-05）"
fi
if [ -n "$caddy_conf" ]; then
  say_info "Caddy 配置文件：${caddy_conf}（手册 Caddy 章节据此追加 api 子域反代段）"
else
  say_warn "未能提取 Caddy --config 路径——手册 Caddy 章节给两种 reload 写法，执行时现场确认"
fi

echo ""
echo "===== WARN 级检查（仅提示，不阻断退出码） ====="

# W1. Docker Hub 可达性（返回 401 即 TLS 链路通；镜像拉取依赖）
code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 8 https://registry-1.docker.io/v2/ 2>/dev/null || echo "000")
if [ "$code" = "401" ] || [ "$code" = "200" ]; then
  say_ok "Docker Hub 可达（HTTP ${code}）"
else
  say_warn "Docker Hub 不可达（HTTP ${code}）——确认已配 registry mirror/加速器，否则 10-up.sh 拉取镜像将失败"
fi

# W2. pecl.php.net 可达性（构建 php 镜像时 pecl install redis-6.3.0 依赖；国内直连常不通）
code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 8 https://pecl.php.net/ 2>/dev/null || echo "000")
if [ "$code" = "200" ]; then
  say_ok "pecl.php.net 可达（HTTP 200）"
else
  say_warn "pecl.php.net 不可达（HTTP ${code}）——国内服务器直连常不通；确认 registry mirror/加速器或网络出口已配，否则 10-up.sh 构建 php 镜像将卡在外网拉取"
fi

# W3. sudo 可用性（10-up/20-install 的 chown 步骤依赖）
if command -v sudo >/dev/null 2>&1; then
  say_ok "sudo 可用（10-up/20-install 的 chown 步骤依赖）"
else
  say_warn "sudo 不可用——10-up.sh/20-install.sh 的 chown 步骤需要 root 权限，请改用 root 执行或先安装 sudo"
fi

echo ""
echo "===== 残留检测（幂等提示，不阻断） ====="
leftover=$(docker ps -a --filter "name=fastshop-" --format '{{.Names}}' 2>/dev/null || true)
if [ -n "$leftover" ]; then
  say_info "已存在 fastshop 容器（重跑幂等，10-up.sh 将复用/重建；project 名由 prod.yml 顶层 name 钉死为 fastshop，与部署目录名解耦）："
  echo "$leftover" | sed 's/^/       /'
else
  say_info "无 fastshop 容器残留（首次部署）"
fi

echo ""
if [ "$FAILED" -ne 0 ]; then
  echo "preflight 未通过——请按上述 [FAIL] 项处理后重跑本脚本"
  exit 1
fi
echo "preflight 全部 FAIL 级检查通过——可继续：本机执行 scripts/push-code.sh，随后服务器执行 scripts/server/10-up.sh"
