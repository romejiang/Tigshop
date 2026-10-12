#!/usr/bin/env bash
# anything 服务器环境探测（scripts/anything/ 新增资产；骨架照 scripts/server/00-preflight.sh）
# 执行位置：【服务器】；纯只读探测，不改动任何系统状态；幂等：可任意重跑
# 与 fastshop 版的差异：FAIL 级新增 ⑦（错误机器反查）与 ⑧（project 名断言）两项；
#   容器名/卷名过滤一律用 ${INSTANCE}- 前缀拼出（零字面量）；rsync 缺失提示改 Ubuntu 口径；
#   Caddy 探测改为「drop-in 目录形态」；compose 只打印实测版本、不断言主版本（目标机 v5.6.0）。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/anything.sh
source "${SCRIPT_DIR}/../lib/anything.sh"

# 注入部署环境（提供 INSTANCE / HTTP_PORT / DEPLOY_ROOT 等）；缺失时仍可跑，只是部分检查退化为默认值
cd "${DEPLOY_ROOT:-$HOME/anything}" 2>/dev/null || cd "$HOME"
if [ -f .env.deploy ]; then
  set -a; . ./.env.deploy; set +a
else
  echo "[WARN] 未找到 .env.deploy——INSTANCE/HTTP_PORT 等将取缺省值，部分检查结论以 .env.deploy 建好后重跑为准" >&2
fi
export DEPLOY_ROOT="${DEPLOY_ROOT:-$HOME/anything}"

FAILED=0
say_fail() { echo "[FAIL] $1"; FAILED=1; }
say_warn() { echo "[WARN] $1"; }
say_ok()   { echo "[ OK ] $1"; }
say_info() { echo "[INFO] $1"; }

echo "===== FAIL 级检查（任一失败整体非零退出） ====="

# 1. docker 版本 ≥ 20（目标机基线 Docker 29.9；本项只判下限，不断言主版本）
if ! command -v docker >/dev/null 2>&1; then
  say_fail "docker 未安装"
else
  docker_major=$(docker version --format '{{.Server.Version}}' 2>/dev/null | cut -d. -f1 || true)
  if [ -z "${docker_major:-}" ] || [ "$docker_major" -lt 20 ] 2>/dev/null; then
    say_fail "docker 版本过低或服务未运行（要求 ≥ 20，实测 ${docker_major:-不可用}）"
  else
    say_ok "docker 版本 $(docker version --format '{{.Server.Version}}') ≥ 20"
  fi
fi

# 2. compose 插件可用（**只打印实测版本，不断言 v2**——目标机 v5.6.0，断言 v2 会假失败）
#    本套件依赖的两种形态：`-p` 覆盖 prod.yml 的 name 键、`config` 子命令可渲染；两者由 ⑧ 与 10-up 断言证明
compose_ver=$(docker compose version --short 2>/dev/null || true)
if [ -z "$compose_ver" ]; then
  say_fail "docker compose 插件不可用（compose 子命令缺失）"
else
  say_ok "compose 版本 ${compose_ver}（只打印实测值，不断言主版本；-p 与 config 两条行为由 ⑧ 断言）"
fi

# 3. 磁盘可用 ≥ 10G（检查当前目录所在分区）
avail_g=$(df -BG . 2>/dev/null | awk 'NR==2 {gsub(/G/,"",$4); print $4}' || true)
if [ -n "${avail_g:-}" ] && [ "$avail_g" -ge 10 ] 2>/dev/null; then
  say_ok "当前分区可用磁盘 ${avail_g}G ≥ 10G"
else
  say_fail "可用磁盘 ${avail_g:-未知}G < 10G——清理后重试"
fi

# 4. HTTP_PORT 空闲，或已被本实例的 nginx 容器占用（重跑幂等通过）
#    容器名过滤与占用归属判断都用 ${INSTANCE}- 前缀拼出，不写字面量
HTTP_PORT="${HTTP_PORT:-8080}"
if ss -ltn 2>/dev/null | awk -v port="$HTTP_PORT" '$4 ~ ":"port"$" {found=1} END {exit !found}'; then
  # 注：不用 `docker ps | grep -q .`（pipefail 下 grep 提前退出 SIGPIPE 上游致误判——upstream 同因 sweep）
  own_nginx=$(docker ps --filter "name=${INSTANCE}-nginx" --format '{{.Names}}' 2>/dev/null || true)
  if [ -n "$own_nginx" ]; then
    say_info "${HTTP_PORT} 已被 ${INSTANCE}-nginx 容器占用（重跑场景，幂等通过）"
  else
    say_fail "${HTTP_PORT} 被非本实例进程占用，本实例 nginx 无法绑定：$(ss -ltnp 2>/dev/null | grep ":${HTTP_PORT}" || echo '（无权限查看进程名）')"
  fi
else
  say_ok "${HTTP_PORT} 端口空闲"
fi

# 5. rsync 存在（接收本机 push-code.sh 同步）。提示语给 Ubuntu 口径（目标机 Ubuntu 26.04）
if command -v rsync >/dev/null 2>&1; then
  say_ok "rsync 已安装（$(rsync --version 2>/dev/null | head -1)）"
else
  say_fail "rsync 缺失——执行：sudo apt-get install -y rsync"
fi

# 6. Caddy 运行中 + 托管形态探测（本实例走 **drop-in 目录**，与 fastshop 的「追加既有 Caddyfile」不同）
caddy_conf=""
if systemctl status caddy >/dev/null 2>&1; then
  say_ok "Caddy 运行中（systemd 托管）"
  caddy_conf=$(systemctl show caddy -p ExecStart 2>/dev/null | grep -oE -- '--config[= ][^ ;]+' | head -1 | sed -E 's/--config[= ]//' || true)
elif ps -o args= -C caddy >/dev/null 2>&1; then
  say_ok "Caddy 运行中（非 systemd 直管）"
  caddy_conf=$(ps -o args= -C caddy 2>/dev/null | grep -oE -- '--config[= ][^ ]+' | head -1 | sed -E 's/--config[= ]//' || true)
else
  say_fail "Caddy 未运行——api 子域反代与 HTTPS 依赖宿主机 Caddy"
fi
if [ -n "$caddy_conf" ]; then
  say_info "Caddy 主配置：${caddy_conf}（手册第 8 章据此定位 drop-in 目录）"
  if grep -q 'import /etc/caddy/Caddyfile.d/' "$caddy_conf" 2>/dev/null; then
    say_info "drop-in 托管形态已确认：${caddy_conf} 含 import /etc/caddy/Caddyfile.d/"
    say_info "计划落地片段：/etc/caddy/Caddyfile.d/${CADDY_SNIPPET:-30-anything.caddyfile}（文件名取 config/配置；编号越大加载越晚）"
  else
    say_warn "未在 ${caddy_conf} 中发现 import /etc/caddy/Caddyfile.d/——本实例的 drop-in 片段将不生效，请按手册第 8 章改用追加既有站点文件的方式"
  fi
  if head -1 "$caddy_conf" 2>/dev/null | grep -qi ansible; then
    say_warn "Caddy 配置疑似 Ansible 托管（首行为 Ansible 签名）：手工 drop-in 可能被 playbook 覆盖——上线后请把它同步进 Ansible 源，否则下次 playbook 运行会删掉它（手册第 8 章）"
  fi
else
  say_warn "未能提取 Caddy 主配置路径——手册第 8 章给两种 reload 写法，执行时现场确认"
fi

# 7. 错误机器反查（本套件最高危威胁 T-mn2-01 的机械护栏）：本机存在另一实例的容器，
#    说明很可能把 anything 脚本跑在了另一台服务器上——立即 FAIL，不做任何后续动作
wrong_machine=$(docker ps -a --filter "name=fastshop-" --format '{{.Names}}' 2>/dev/null || true)
if [ -n "$wrong_machine" ]; then
  say_fail "检出另一实例的容器（name=fastshop-*）——本机很可能是**另一台服务器**，请确认执行位置后再继续："
  echo "$wrong_machine" | sed 's/^/       /'
else
  say_ok "未检出另一实例的容器——执行位置判断通过"
fi

# 8. project 名断言（只读形态的 10-up 硬门）：两个 compose 文件都在时才判，缺任一个即首跑正常态
if [ -f docker-compose.yml ] && [ -f docker-compose.prod.yml ]; then
  build_cf
  # 注：先捕获再判定，**绝不用 `… | grep -q`**——pipefail 下 grep 命中即退会让上游收 SIGPIPE
  #     致误报（upstream 已实证，与 cdn-refresh 同因）
  CF_RENDER=$($CF config 2>/dev/null || true)
  if [ -z "$CF_RENDER" ]; then
    say_fail "\$CF config 无输出——compose 文件不可渲染或 .env.deploy 缺必需变量，先修好再起栈"
  else
    proj=$(printf '%s\n' "$CF_RENDER" | sed -n 's/^name:[[:space:]]*//p' | head -1)
    if [ "$proj" = "$INSTANCE" ]; then
      say_ok "project 名断言通过：config 解析出 name=${proj}（-p 生效，容器/网络/卷名均以 ${INSTANCE}- 打头）"
    else
      say_fail "project 名断言失败：config 解析出 name=${proj:-（未出现）}，期望 ${INSTANCE}——-p 未生效或 Compose 行为变化，见手册首跑验证章"
    fi
    if printf '%s' "$CF_RENDER" | grep -Eq 'zz-dev\.ini|"3307"|"6380"|:3307:3306|:6380:6379'; then
      say_fail "检出本地开发 override 痕迹（3307/6380 端口或 zz-dev.ini），override 混入，停止起栈"
    else
      say_ok "override 未混入（双 -f 钉死生效）"
    fi
  fi
else
  say_info "部署目录下两 compose 文件未齐（首跑正常）：project 名与 override 两条断言由 push-code 后的 10-up.sh 覆盖"
fi

echo ""
echo "===== WARN 级检查（仅提示，不阻断退出码） ====="

# W1. Docker Hub 可达性（返回 401 即 TLS 链路通；镜像拉取依赖）
code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 8 https://registry-1.docker.io/v2/ 2>/dev/null || echo "000")
if [ "$code" = "401" ] || [ "$code" = "200" ]; then
  say_ok "Docker Hub 可达（HTTP ${code}）"
else
  say_warn "Docker Hub 不可达（HTTP ${code}）——确认已配 registry mirror/加速器，否则 10-up.sh 拉取 nginx/mysql/redis 基础镜像将失败"
fi

# W2. sudo 可用性（10-up/20-install 的 chown 步骤依赖）
if command -v sudo >/dev/null 2>&1; then
  say_ok "sudo 可用（10-up/20-install 的 chown 步骤依赖）"
else
  say_warn "sudo 不可用——10-up.sh/20-install.sh 的 chown 步骤需要 root 权限，请改用 root 执行或先安装 sudo"
fi

# W3. 内存与 80/443 现状（信息行，不做任何调优——见下）
mem_total=$(awk '/MemTotal/ {printf "%.1f", $2/1024/1024}' /proc/meminfo 2>/dev/null || echo "未知")
say_info "内存总量 ${mem_total}G：**未调优（默认参数）**——mysql InnoDB buffer pool 默认 128MB、redis 小数据集、nginx 极轻、php-fpm 按 zz-prod.ini 的 memory_limit=256M 逐 worker 计，整套栈常驻远低于总量；如有压力再议（两个 compose 文件均不可改，真要调也只能用不可改文件之外的手段）"
port80=$(ss -ltn 2>/dev/null | awk '$4 ~ ":80$" {found=1} END {exit !found}' && echo "占用" || echo "空闲")
port443=$(ss -ltn 2>/dev/null | awk '$4 ~ ":443$" {found=1} END {exit !found}' && echo "占用" || echo "空闲")
say_info "宿主 80/443 现状：80 ${port80}、443 ${port443}（本实例 nginx 只绑 127.0.0.1:${HTTP_PORT}，不占用这两者；占用者应为 Caddy 等既有站点）"

echo ""
if [ "$FAILED" -ne 0 ]; then
  echo "preflight 未通过——请按上述 [FAIL] 项处理后重跑本脚本"
  exit 1
fi
echo "preflight 全部 FAIL 级检查通过——可继续：本机执行 ./scripts/anything/push-code.sh，随后服务器执行 ./scripts/anything/server/10-up.sh"
