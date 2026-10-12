#!/usr/bin/env bash
# anything Admin 一键发布：构建 → OSS 上传 → CDN 刷新（scripts/anything/ 新增资产；骨架照 scripts/deploy-admin.sh）
# 执行位置：【本机 Mac】；幂等：三段均可重复执行（npm ci 锁文件安装 / -u 增量上传 / CDN 刷新无副作用）
# 回滚：OSS 控制台回退历史版本，或 git 检出旧版本后重跑本脚本
#
# 为什么必须是**三段强制配对**：产物目录 view/Tigshop-Admin/admin-dist/ 是两个实例共用的同一份
# （路径由前端工程决定，改不动），一键脚本是唯一能保证「构建后立刻上传到本实例 bucket」的路径——
# 分步手工执行时若在两实例之间来回切，会把另一实例的产物传进本实例 bucket（oss-upload 的新鲜度门兜底）。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/anything.sh
source "${SCRIPT_DIR}/lib/anything.sh"
load_config "${SCRIPT_DIR}"
require_var ADMIN_DOMAIN "见 scripts/anything/config.env（后台前端域名）"
require_var ADMIN_BUCKET "见 scripts/anything/config.env（Admin 产物 bucket）"

echo "===== anything Admin 一键发布：构建 → OSS 上传 → CDN 刷新 ====="
echo "--- [1/3] 构建（守门断言 + vite build） ---"
"$SCRIPT_DIR/build-admin.sh"
echo "--- [2/3] OSS 上传 → oss://${ADMIN_BUCKET}/ ---"
"$SCRIPT_DIR/oss-upload.sh" admin
echo "--- [3/3] CDN 刷新 → ${ADMIN_DOMAIN} ---"
"$SCRIPT_DIR/cdn-refresh.sh" admin

echo ""
echo "Admin 发布完成。验证（CDN 刷新通常数分钟内生效，可加 ?v=随机值绕过缓存）："
echo "  curl -s -o /dev/null -w '%{http_code}\n' https://${ADMIN_DOMAIN}/"
