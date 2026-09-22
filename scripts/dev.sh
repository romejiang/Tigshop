#!/usr/bin/env bash
# FastShop 本地开发环境 compose 包装（单一入口）
# 依据：与 scripts/server/cf.sh 对称——服务器显式钉死生产双 -f，本机显式钉死本地 base + 本地开发 override 双 -f
# 执行位置：【本机 Mac】；幂等：up/status 可任意重跑；down 保留 named volume，数据不丢（down -v 清卷需输入 YES 确认）
# 用法：./scripts/dev.sh [up|down|status|logs|restart|exec]（默认子命令 up）
set -euo pipefail

# --- 路径解析：一切 compose 调用以仓库根为工作目录（与 scripts/server/cf.sh 的 cd 套路一致） ---
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "$REPO_ROOT"

# --- 本地便捷配置（仓库根 .env.local：被 .gitignore 的 *.local 覆盖，不入 git、不上服务器） ---
# 与 scripts/push-code.sh 第 12-20 行同款机制：跳过空行与 # 注释行，已显式设置的环境变量优先。
# 本脚本不依赖其中任何变量，但有了它 HTTP_PORT / MYSQL_PORT / REDIS_PORT / DB_* 即可覆盖 compose 缺省
# （无该文件时一切走 compose 缺省）。
ENV_LOCAL="${REPO_ROOT}/.env.local"
if [ -f "$ENV_LOCAL" ]; then
  while IFS= read -r _line; do
    case "$_line" in ''|\#*) continue ;; esac
    _key="${_line%%=*}"
    if [ -n "${!_key:-}" ]; then continue; fi
    export "$_line"
  done < "$ENV_LOCAL"
  unset _line _key
fi

# --- 公共函数库：只复用 require_cmd 与 confirm_danger ---
# shellcheck source=lib/preflight.sh
source "${SCRIPT_DIR}/lib/preflight.sh"
# 该库同时把 CF 定义为「base + 服务器生产编排文件」的生产对，本脚本一律不用它：
# set -u 下任何误用 $CF 会当场失败，而不是静默把生产形态套到本机。
unset CF

# require_cmd 只检二进制存在性，不检 daemon 是否在跑——daemon 未启动由随后的 dc up -d 自然报错暴露
require_cmd docker "请先安装 Docker Desktop"
require_cmd curl

# --- 本地 compose 收敛为唯一函数 ---
# 本机所有 compose 调用必须走 dc；本地双 -f 字面量只允许出现在这一处（与服务器 cf.sh 的 CF 对称）。
# 函数式（而非 DC="..."; $DC xxx 字符串式）避免未加引号的分词陷阱与 SC2086。
dc() { docker compose -f docker-compose.yml -f docker-compose.override.yml "$@"; }

SUB="${1:-up}"
if [ "$#" -gt 0 ]; then shift; fi

# 本机入口端口：与 compose 缺省一致，可被 .env.local 的 HTTP_PORT 覆盖
PORT="${HTTP_PORT:-8080}"

case "$SUB" in
  up)
    # 不带 --build：镜像缺失时 compose 自动构建，已存在则秒起；需强制重建由用户显式追加 --build 经 "$@" 透传
    dc up -d "$@"

    # --- 轮询 mysql healthy（最多 90 秒）---
    echo "等待 mysql healthy（最多 90 秒）..."
    mysql_ok=""
    for _ in $(seq 1 30); do
      cid=$(dc ps -q mysql 2>/dev/null || true)
      status=$(docker inspect --format '{{.State.Health.Status}}' "$cid" 2>/dev/null || echo "missing")
      if [ "$status" = "healthy" ]; then mysql_ok=1; break; fi
      sleep 3
    done
    [ -n "$mysql_ok" ] || { echo "[FAIL] mysql 90 秒内未 healthy——执行 ./scripts/dev.sh logs mysql 排查" >&2; exit 1; }
    echo "[ OK ] mysql healthy"

    # --- 五容器状态 ---
    dc ps

    # --- API 探针（一律 GET：url_route_must 下路由仅以 GET 注册，其它方法不匹配任何路由会渲染 500） ---
    # 判定纪律：先捕获到变量再 printf %s | grep——pipefail 下「命令 | grep -q」会因上游收 SIGPIPE 被杀而误报
    # （本仓库已两次实证）。这是起栈完成度的硬断言，不静默降级为提示。
    base_resp=$(curl -s --max-time 10 "http://127.0.0.1:${PORT}/api/common/config/base" || true)
    if printf '%s' "$base_resp" | grep -q '"code":0'; then
      echo "[ OK ] shop API 探针 http://127.0.0.1:${PORT}/api/common/config/base 返回 code:0"
    else
      echo "[FAIL] 栈已起但 API 未就绪（可能尚未安装，或 php 容器异常）——执行 ./scripts/dev.sh logs php nginx 排查" >&2
      exit 1
    fi

    # --- 本机访问入口（端口一律用 ${PORT}，不硬编码） ---
    echo ""
    echo "本机访问入口："
    echo "  PC 商城:  http://localhost:${PORT}/"
    echo "  后台:     http://localhost:${PORT}/admin"
    echo "  H5:       http://localhost:${PORT}/mobile"
    echo "  API 探针: http://127.0.0.1:${PORT}/api/common/config/base"
    echo "[INFO] 宿主前端 dev server（Admin / Uniapp H5，端口以各自启动命令为准）由用户自行启动，不在本脚本职责内"
    ;;
  down)
    # down -v / --volumes 是危险门：会连 named volume 一起清除，本地库与已安装态全毁
    danger=""
    for a in "$@"; do
      case "$a" in
        -v|--volumes) danger=1 ;;
      esac
    done
    if [ -n "$danger" ]; then
      echo "[WARN] docker compose down --volumes 将删除 named volume（fastshop_mysql-data / fastshop_redis-data）：本地库与用户上传文件全毁。" >&2
      echo "[WARN] 宿主 php/.env 与 php/install.lock 不在卷内——只 down -v 会留下 install.lock 与空库的坏状态，需一并删除后才能重跑安装向导。" >&2
      confirm_danger "docker compose down --volumes（本地数据卷将被清除）"
      dc down "$@"
      echo "[ OK ] 本地栈与数据卷已清除（重跑 ./scripts/dev.sh up 后需删除 php/.env 与 php/install.lock 并重新走安装向导）"
    else
      dc down "$@"
      echo "[ OK ] 本地栈已停止（named volume 保留，重跑 ./scripts/dev.sh up 即可恢复）"
    fi
    ;;
  status)
    dc ps "$@"
    ;;
  help|-h|--help)
    echo "用法：./scripts/dev.sh [子命令] [参数...]（默认子命令 up）"
    echo ""
    echo "  up       起栈（幂等：已运行则原样复用）→ 等 mysql healthy → 打印五容器状态表与 API 探针结果"
    echo "  down     停栈，保留 named volume（数据不丢）"
    echo "  status   五容器状态表（= ps）"
    echo "  logs / restart / exec / config / build / pull ...  参数原样透传 compose，脚本自身零副作用"
    echo ""
    echo "本机入口：PC 商城 http://localhost:${PORT}/ ｜ 后台 http://localhost:${PORT}/admin ｜ H5 http://localhost:${PORT}/mobile"
    echo "          API 探针 http://127.0.0.1:${PORT}/api/common/config/base（一律 GET）"
    echo "本机一切 compose 调用走本地双 -f，与服务器 cf.sh 对称"
    ;;
  *)
    # logs / restart / exec / config / build / pull 等全部原样透传，脚本自身零副作用
    dc "$SUB" "$@"
    ;;
esac
