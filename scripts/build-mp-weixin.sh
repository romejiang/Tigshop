#!/usr/bin/env bash
# FastShop 微信小程序生产构建（quick-260925-4g7 新增资产）
# 依据：微信小程序三道上传墙——① 产物非法路径（含 `..` 的路径被微信以 -80437 拒绝）；
#       ② 主包 2MB 上限（上一轮实测 9.28MB，删产物 static/mini 后 1.39MB）；
#       ③ 产物 AppID 需取自 src/manifest.json 的 mp-weixin.appid（上游模板留的是示例值）
# 执行位置：【本机 Mac】；幂等：产物目录先清空重建，npm ci 锁文件安装与 uni build 均可重复执行，无累积副作用
# 回滚：git 检出旧版本后重新构建
set -euo pipefail

# --- 定位仓库根与前端目录（脚本可从任意目录调用） ---
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"
APP_DIR="view/Tigshop-Uniapp"
ENV_FILE="${APP_DIR}/.env.production"
DIST_DIR="${APP_DIR}/dist/build/mp-weixin"
EXPECT_APPID="wxd4359032afcbfa04"
LIMIT_BYTES=2097152 # 2MB＝微信小程序主包与单个分包上限（20MB 总包不在本脚本口径内）

# --- 守门断言（先于一切重活，T-02-10：目标 API 地址缺失即拒绝打包） ---
# .env.production 受本地 secret-handling 权限保护，由用户按 02-03 手册逐字写入目标值，本脚本只做守门校验
fail_guard() {
  echo "[FAIL] $1" >&2
  echo "       请按 scripts/README.md 第 9 章写入 ${ENV_FILE} 目标值" >&2
  exit 1
}

[ -f "$ENV_FILE" ] || fail_guard "${ENV_FILE} 不存在"
# 整行精确匹配（允许行尾空白/CRLF）；值被改错（如指向 localhost）同样拒绝打包
grep -q '^VITE_API_URL=https://api.shop.everythingisnumber.cn[[:space:]]*$' "$ENV_FILE" \
  || fail_guard "${ENV_FILE} 缺少目标值 VITE_API_URL=https://api.shop.everythingisnumber.cn"
grep -q '^VITE_API_PREFIX=/api/[[:space:]]*$' "$ENV_FILE" \
  || fail_guard "${ENV_FILE} 缺少目标值 VITE_API_PREFIX=/api/"
# 第三条为本脚本特有，且是下方「删除产物 static/mini」动作的安全前提：
# 一旦 VITE_STATIC_RESOURCE 被改成相对路径，小程序运行时会去读本地文件，此时删掉 static/mini 会让图片全挂
# ——须先改删除策略再打包，不能只靠本脚本的注释提醒。注意该行等号两侧在原文件里带空格，正则必须容错。
grep -Eq '^VITE_STATIC_RESOURCE[[:space:]]*=[[:space:]]*https://h5\.shop\.everythingisnumber\.cn/static/mini[[:space:]]*$' "$ENV_FILE" \
  || fail_guard "${ENV_FILE} 的 VITE_STATIC_RESOURCE 不是 h5 域名的绝对 URL——本脚本会删除产物内 static/mini，仅在运行时走网络地址时才安全"
echo "[OK] 守门断言通过：.env.production 三条目标值齐备"

# --- 前置检查：npm 可用（D-14 本机构建） ---
command -v npm >/dev/null 2>&1 \
  || { echo "[FAIL] 缺少 npm——请先安装 Node.js（见 scripts/README.md 第 9 章）" >&2; exit 1; }

# --- 体积口径：逐文件字节合计（禁用 du 系） ---
# 本机 APFS 块对齐会把实测 1.39MB 的主包放大成 3372KB（规划期实证），2MB 门会假失败。
# stat 方言自适应：BSD/macOS 用 -f%z，GNU 用 -c%s。
if stat -f%z /dev/null >/dev/null 2>&1; then
  STAT_FMT="-f%z"
else
  STAT_FMT="-c%s"
fi
sum_bytes() {
  [ -d "$1" ] || {
    echo 0
    return
  }
  find "$1" -type f -exec stat "$STAT_FMT" {} + | awk '{s+=$1} END{print s+0}'
}
kb_of() { echo $(($1 / 1024)); }
mb_of() { awk -v b="$1" 'BEGIN{printf "%.2f", b/1024/1024}'; }

# --- 构建前清空产物目录（两道门成立的前提，不是洁癖） ---
# 微信开发者工具会回写产物目录（project.config.json 的 appid、project.private.config.json），
# 陈旧产物会让「产物 AppID 门」与「非法路径门」双双假通过——现存产物的 appid 就曾被工具回写成正式值。
# 清空后产物 100% 由本次源码生成。
rm -rf "$DIST_DIR"

# --- 主逻辑：锁文件安装 + 生产构建（仅用既有 npm script 名，不自造构建命令；输出原样透传） ---
cd "$APP_DIR"
npm ci
npm run build:mp-weixin
cd "$REPO_ROOT"

# --- 清理产物内冗余的 static/mini（主包 2MB 上限的唯一超限项） ---
# 为什么可以删（证据链）：
#   1) 小程序运行时所有图片/图标都走 staticResource()（view/Tigshop-Uniapp/src/utils/index.ts:360-368），
#      它取 VITE_STATIC_RESOURCE 的 h5 绝对 URL 走网络分支（isUrl 判定为真），不读本地文件；
#   2) 源码对本地 static/mini 零引用（全库唯一命中是 src/components/rec-product/index.vue 里指向第三方
#      demo 域名的绝对 URL，与本目录无关）；tabBar 兜底图标在 static/images/，属另一目录，不受影响；
#   3) 该目录是给 H5 产物上传 OSS 用的同源副本（scripts/oss-upload.sh 上传 dist/build/h5/ 到 oss://h5-shop-yang/），
#      小程序端用不到它。
# 不删则主包 ~9MB，远超微信 2MB 上限，上传必被拒。
if [ -d "$DIST_DIR/static/mini" ]; then
  _mini_bytes=$(sum_bytes "$DIST_DIR/static/mini")
  echo "[ OK ] 删除产物内 static/mini（释放 $(mb_of "$_mini_bytes") MB = $(kb_of "$_mini_bytes") KB）"
  rm -rf "$DIST_DIR/static/mini"
else
  echo "[WARN] 产物内无 static/mini 目录——本次构建未拷贝该目录，删除动作退化为空操作"
fi

# --- 五道门（全在清理之后；任一失败非零退出） ---

# 门 1：产物存在
[ -s "$DIST_DIR/app.json" ] \
  || { echo "[FAIL] 产物 ${DIST_DIR}/app.json 不存在或为空——构建异常，请检查上方 uni build 输出" >&2; exit 1; }
echo "[ OK ] 门 1 产物存在：${DIST_DIR}/app.json 非空"

# 门 2：非法路径门（微信 -80437 的实体）
# 必须用 find 通配而非 grep 正则：本机 grep 实为 ugrep，模式中的 `$` 会被当成锚点（UAT 实证）
_bad_paths=$(find "$DIST_DIR" -name '*..*')
if [ -n "$_bad_paths" ]; then
  echo "[FAIL] 产物含非法路径（微信以 -80437 拒绝上传）：" >&2
  printf '%s\n' "$_bad_paths" >&2
  echo "       诊断：① 源码侧 find ${APP_DIR}/src -name '*..*' 是否为空（文件名笔误即根因，用 git mv 改名）；" >&2
  echo "             ② 源码干净则说明路径来自源码以外的来源，请停下排查，不要放宽本门。" >&2
  exit 1
fi
echo "[ OK ] 门 2 非法路径：产物内无含 '..' 的路径"

# 门 3：API 域名注入抽查（与 build-h5.sh 同口径）
if ! grep -rq --include='*.js' 'api\.shop\.everythingisnumber\.cn' "$DIST_DIR"; then
  echo "[FAIL] 产物 js 中未抽查到 api.shop.everythingisnumber.cn——API 地址未注入，请检查 ${ENV_FILE}" >&2
  exit 1
fi
echo "[ OK ] 门 3 域名注入：产物 js 已抽查到 API 域名"

# 门 4：产物 AppID 门
# 上游模板在 src/manifest.json 的 mp-weixin.appid 留的是示例值——最容易漏改，且症状只在导入开发者工具时才暴露
_appid_lines=$(grep -c '"appid"' "$DIST_DIR/project.config.json" || true)
if ! grep -Eq "\"appid\"[[:space:]]*:[[:space:]]*\"${EXPECT_APPID}\"" "$DIST_DIR/project.config.json" \
  || [ "$_appid_lines" != "1" ]; then
  echo "[FAIL] 产物 project.config.json 的 appid 不是唯一且等于 ${EXPECT_APPID}（实测 ${_appid_lines} 处 appid）" >&2
  echo "       典型症状：${APP_DIR}/src/manifest.json 的 mp-weixin.appid 仍是上游模板示例值，改后重新构建即可" >&2
  exit 1
fi
echo "[ OK ] 门 4 产物 AppID：${EXPECT_APPID}（唯一一处，由 src/manifest.json 驱动）"

# 门 5：体积门（主包与每个分包各 ≤ 2MB）
# 分包根名单从 src/pages.json 的 subPackages "root" 派生，不硬编码；主包 = 全产物 − 分包合计
_sub_roots=$(grep -oE '"root"[[:space:]]*:[[:space:]]*"[^"]+"' "${APP_DIR}/src/pages.json" \
  | sed -E 's/.*"root"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/')
_total=$(sum_bytes "$DIST_DIR")
if [ -z "$_sub_roots" ]; then
  echo "[WARN] 未从 ${APP_DIR}/src/pages.json 派生出任何分包根——体积门退化为「主包 = 全产物」" >&2
  _main=$_total
  _max_sub=0
  _max_sub_name="（无分包）"
else
  _sub_total=0
  _max_sub=0
  _max_sub_name=""
  for _root in $_sub_roots; do
    _b=$(sum_bytes "$DIST_DIR/$_root")
    printf '      分包 %-22s %6s KB\n' "$_root" "$(kb_of "$_b")"
    if [ "$_b" -gt "$_max_sub" ]; then
      _max_sub=$_b
      _max_sub_name=$_root
    fi
    [ "$_b" -le "$LIMIT_BYTES" ] \
      || { echo "[FAIL] 分包 ${_root} 体积 $(kb_of "$_b") KB 超过上限 2048 KB" >&2; exit 1; }
    _sub_total=$((_sub_total + _b))
  done
  _main=$((_total - _sub_total))
fi
[ "$_main" -le "$LIMIT_BYTES" ] \
  || {
    echo "[FAIL] 主包体积 $(kb_of "$_main") KB 超过上限 2048 KB" >&2
    echo "       处置：有新的本地静态资源被打进主包。应改走 staticResource() 的网络地址（见本脚本 static/mini 豁免注释），" >&2
    echo "             而不是抬高 LIMIT_BYTES 阈值。" >&2
    exit 1
  }
echo "[ OK ] 门 5 体积：主包 $(mb_of "$_main") MB（$(kb_of "$_main") KB） ≤ 2048 KB"
if [ "$_max_sub" -gt 0 ]; then
  echo "      最大分包 ${_max_sub_name} $(mb_of "$_max_sub") MB（$(kb_of "$_max_sub") KB） ≤ 2048 KB"
fi

echo ""
echo "小程序构建完成，产物目录：${DIST_DIR}/（合计 $(mb_of "$_total") MB）"
echo "下一步：微信开发者工具导入该目录 → 上传。AppID（${EXPECT_APPID}）已内置在 ${APP_DIR}/src/manifest.json，无需再手动覆盖。"
echo "上传前置：小程序后台「服务器域名」白名单 + 公网可达的校验文件（见 scripts/README.md 第 10 章）。"
