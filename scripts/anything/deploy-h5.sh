#!/usr/bin/env bash
# anything H5 一键发布：构建 → OSS 上传 → CDN 刷新（scripts/anything/ 新增资产；骨架照 scripts/deploy-h5.sh）
# 执行位置：【本机 Mac】；幂等：三段均可重复执行（npm ci 锁文件安装 / -u 增量上传 / CDN 刷新无副作用）
# 回滚：OSS 控制台回退历史版本，或 git 检出旧版本后重跑本脚本
#
# 为什么必须是**三段强制配对**：产物目录 view/Tigshop-Uniapp/dist/build/h5/ 是两个实例共用的同一份
# （路径由前端工程决定，改不动），一键脚本是唯一能保证「构建后立刻上传到本实例 bucket」的路径——
# 分步手工执行时若在两实例之间来回切，会把另一实例的产物传进本实例 bucket（oss-upload 的新鲜度门兜底）。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/anything.sh
source "${SCRIPT_DIR}/lib/anything.sh"
load_config "${SCRIPT_DIR}"
require_var H5_DOMAIN "见 scripts/anything/config.env（H5 前端域名）"
require_var H5_BUCKET "见 scripts/anything/config.env（H5 产物 bucket）"

echo "===== anything H5 一键发布：构建 → OSS 上传 → CDN 刷新 ====="
echo "--- [1/3] 构建（守门断言 + uni build:h5） ---"
"$SCRIPT_DIR/build-h5.sh"
echo "--- [2/3] OSS 上传 → oss://${H5_BUCKET}/ ---"
"$SCRIPT_DIR/oss-upload.sh" h5
echo "--- [3/3] CDN 刷新 → ${H5_DOMAIN} ---"
"$SCRIPT_DIR/cdn-refresh.sh" h5

echo ""
echo "H5 发布完成。验证（CDN 刷新通常数分钟内生效，可加 ?v=随机值绕过缓存）："
echo "  curl -s -o /dev/null -w '%{http_code}\n' https://${H5_DOMAIN}/"
echo "  curl -s -o /dev/null -w '%{http_code}\n' https://${H5_DOMAIN}/pages/index/index   # 深链须 200"
echo ""
echo "提示：深链 404 状态码（内容正常）＝OSS 静态托管的「错误文档响应码」未选 200，回手册第 1 章补配。"
echo "      DNS 侧如需复核，跑 ./scripts/anything/dns-check.sh（DoH 判据 + 通配基线对比）。"
