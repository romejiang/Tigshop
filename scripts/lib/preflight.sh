#!/usr/bin/env bash
# FastShop 公共前置检查函数库（Phase 2 新增资产）
# 依据：.planning/phases/02-docker/02-RESEARCH.md Code Example C-7 + 02-CONTEXT.md D-00
# 本文件只定义函数/变量，被各脚本 source；不执行任何副作用

# compose 双文件命令前缀（P-01：服务器一切 compose 操作钉死显式 -f 双文件，关闭 override 自动发现）
CF="docker compose -f docker-compose.yml -f docker-compose.prod.yml"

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
