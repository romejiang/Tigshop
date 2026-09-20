#!/usr/bin/env bash
# FastShop H5 一键发布：构建 → OSS 上传 → CDN 刷新（Phase 2 新增资产）
# 依据：02-CONTEXT.md D-08/D-14/D-15/D-16 + 02-03 手册第 9 章
# 执行位置：【本机 Mac】；幂等：三段均可重复执行（npm ci 锁文件安装 / -u 增量上传 / CDN 刷新无副作用）
# 回滚：OSS 控制台回退历史版本，或 git 检出旧版本后重跑本脚本
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "===== H5 一键发布：构建 → OSS 上传 → CDN 刷新 ====="
echo "--- [1/3] 构建（守门断言 + uni build:h5） ---"
"$SCRIPT_DIR/build-h5.sh"
echo "--- [2/3] OSS 上传 → oss://h5-shop-yang/ ---"
"$SCRIPT_DIR/oss-upload.sh" h5
echo "--- [3/3] CDN 刷新 → h5.shop.everythingisnumber.cn ---"
"$SCRIPT_DIR/cdn-refresh.sh" h5

echo ""
echo "H5 发布完成。验证（CDN 刷新通常数分钟内生效，可加 ?v=随机值绕过缓存）："
echo "  curl -s -o /dev/null -w '%{http_code}\n' https://h5.shop.everythingisnumber.cn/"
echo "  curl -s -o /dev/null -w '%{http_code}\n' https://h5.shop.everythingisnumber.cn/pages/index/index   # 深链须 200"
