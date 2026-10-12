#!/usr/bin/env bash
# anything 公共函数库（scripts/anything/ 全套本机脚本 source 本文件；自身零副作用）
#
# 上游与分叉原因：本文件是 scripts/lib/preflight.sh 的**分叉副本**，不是 source 上游——
#   上游的 CF 写死了 fastshop 的 compose 文件对与 project 名（`docker compose -f ... -f ...`，无 -p），
#   本实例必须为每条 compose 命令携带 `-p $INSTANCE`（否则 docker-compose.prod.yml 的 name 键
#   ——值为另一实例名——会生效，容器/网络/卷全落到那一边）。
#   改动本文件时请在提交信息里注明是否同步上游（add-alongside 的漂移债对冲手段，见本套件手册）。
#
# 红线（T-mn2-01，本套件最高危威胁的载体）：本库与整套 anything 脚本**永不读取**仓库根的 .env.local——
#   那里的 SERVER_HOST / DEPLOY_USER 属于另一个实例（fastshop），读了就等于把 anything 的代码推到
#   fastshop 的服务器上。本套件的服务器地址一律来自 scripts/anything/config.env（本机侧）
#   或服务器部署目录下的 .env.deploy（服务器侧）。

# ── 配置加载（本机侧入口；服务器侧脚本一律不调用它——config.env 是本机文件、不推服务器）──
load_config() {
  local dir="${1:-}"
  if [ -z "$dir" ]; then
    dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
  fi
  local conf="${dir}/config.env"
  if [ ! -f "$conf" ]; then
    echo "[FAIL] 缺少配置 ${conf}——请先执行：cp ${dir}/config.env.example ${dir}/config.env，并填入留空的键" >&2
    exit 1
  fi
  # 逐行读入：跳过空行与 # 注释；已显式设置的进程环境变量优先（与既有 .env.local 加载器同语义）
  local _line _key
  while IFS= read -r _line || [ -n "$_line" ]; do
    case "$_line" in ''|\#*) continue ;; esac
    _key="${_line%%=*}"
    if [ -n "${!_key:-}" ]; then continue; fi
    export "$_line"
  done < "$conf"
  unset _line _key
  # 实例护栏一：缺 INSTANCE 即拒绝——它是 -p 的唯一取值，缺了 project 名会静默落到另一实例名下
  if [ -z "${INSTANCE:-}" ]; then
    echo "[FAIL] ${conf} 缺少 INSTANCE——它是 compose project 名与容器/卷名前缀（-p 的唯一取值），必须显式设置" >&2
    exit 1
  fi
  # 实例护栏二：INSTANCE 不得是另一个实例的名字——防把 fastshop 的值填进来把代码推到另一台机器
  if [ "$INSTANCE" = "fastshop" ]; then
    echo "[FAIL] INSTANCE=fastshop——本套件服务的是另一个实例，拒绝以另一实例身份执行（请检查 ${conf}）" >&2
    exit 1
  fi
}

# ── 以下两个 require_* 与 confirm_danger 逐字照抄上游 scripts/lib/preflight.sh（保持两侧可 diff，
#    未来 promote 成参数化单套件时省事）；仅把提示文案里的手册名换成 anything 自己的 ──

# require_var VAR_NAME ["手册章节提示"]——必需环境变量未设置即报错退出
require_var() {
  local name="$1" hint="${2:-}"
  if [ -z "${!name:-}" ]; then
    echo "[FAIL] 必需环境变量 ${name} 未设置${hint:+（${hint}）}" >&2
    exit 1
  fi
}

# require_cmd CMD ["安装提示"]——缺少命令即报错退出
require_cmd() {
  local cmd="$1" hint="${2:-}"
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "[FAIL] 缺少命令 ${cmd}${hint:+——${hint}}" >&2
    exit 1
  fi
}

# confirm_danger "操作描述"——危险操作需显式输入 YES 才继续
confirm_danger() {
  local what="$1" answer
  echo "危险操作：${what}"
  read -r -p "确认执行请输入 YES: " answer
  if [ "$answer" != "YES" ]; then
    echo "已取消"
    exit 1
  fi
}

# ── 服务器侧入口：由**已注入**的 $INSTANCE 构造同一个 CF（服务器侧来自 .env.deploy，
#    经 `set -a; . ./.env.deploy; set +a` 注入）。INSTANCE 为空即 [FAIL]——
#    服务器侧不 load_config（config.env 是本机文件、在 push-code 的排除清单内），两个入口共用一个库，
#    避免服务器上出现两份互相矛盾的配置。
#    用法：source 本文件 → build_cf → 之后用 $CF ──
build_cf() {
  if [ -z "${INSTANCE:-}" ]; then
    echo "[FAIL] 环境变量 INSTANCE 未设置——compose 需要 -p \$INSTANCE；请先在部署目录执行 set -a; . ./.env.deploy; set +a（见手册起栈章）" >&2
    exit 1
  fi
  CF="docker compose -p ${INSTANCE} -f docker-compose.yml -f docker-compose.prod.yml"
}

# ── 本机侧 compose 命令前缀（P-01 升级：-p + 双 -f 三件套）──
# 使用前提：已 load_config（$INSTANCE 已注入）。写入顺序固定为 -p 在 -f 之前，便于与仓库版逐字比对。
# 语义：-p 覆盖 docker-compose.prod.yml 的 name 键（本机 Compose v5.1.4 实测；服务器 v5.6.0 由
#       10-up.sh 与 00-preflight.sh 的同一条断言在首跑证明）；双 -f 关闭 override 自动发现。
# 引号红线（本机实测）：$CF 是**未加引号展开**使用的（词拆分发生在展开之后），变量值里内嵌的引号
#   字符会原样进入 argv——若把取值拼成带引号形态，compose 会收到带引号的项目名并报
#   invalid project name，所有 $CF 调用随之失败。故两处 CF 的 -p 取值一律不加引号。
CF="docker compose -p ${INSTANCE:-} -f docker-compose.yml -f docker-compose.prod.yml"
