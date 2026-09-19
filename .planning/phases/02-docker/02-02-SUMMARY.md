---
phase: 02-docker
plan: 02
subsystem: infra
tags: [bash, vite, uniapp, ossutil, aliyun-cli, cdn, oss, frontend-pipeline, deployment]

requires:
  - phase: 02-docker (02-CONTEXT/02-RESEARCH/02-PATTERNS)
    provides: D-07/D-08/D-09 域名与 bucket 既定事实、D-14 本机构建、D-15/D-16 工具与凭证约束、C-5 构建/上传/刷新命令基底、P-09 SPA 托管四项
provides:
  - scripts/build-admin.sh（守门断言先行于 npm ci；目标值缺失/改错即拒绝打包；产物 index.html 非空断言 + js 域名注入抽查）
  - scripts/build-h5.sh（同构守门 + npm run build:h5 + dist/build/h5 产物断言）
  - scripts/oss-upload.sh（前置三检 + ossutil64 cp -r -u -f 双 bucket 增量同步 + ls 抽查；命令行零凭证，v1 无 profile 形态）
  - scripts/cdn-refresh.sh（aliyun + profile everything 前置探测；双域名 RefreshObjectCaches Directory 级刷新；RefreshTaskId 透传）
affects: [02-03 部署手册, phase-末 UAT 收割, DEPLOY-05 端到端验收]

actuals:
  tokens: 1937
  tasks: 2
  commits: 2
plan_head_before: 05b91f70d0e6f029b8872ea34a49ed08369ae307

tech-stack:
  added: []
  patterns:
    - "守门断言先行于一切重活：env 目标值整行锚定校验（容忍 CRLF/行尾空白），缺失或改错即非零退出并指向手册章节"
    - "零凭证 CLI 发布：ossutil64 走默认 ~/.ossutilconfig、aliyun 走 --profile everything，脚本零密钥字面量零内联参数"
    - "验收 grep 安全注释：参数形态字面量（profile/delete 类）不进注释，防 grep 断言误报（02-01 同类模式）"

key-files:
  created:
    - scripts/build-admin.sh
    - scripts/build-h5.sh
    - scripts/oss-upload.sh
    - scripts/cdn-refresh.sh
  modified: []

key-decisions:
  - "守门断言采用整行锚定正则（^值[[:space:]]*$）：容忍 CRLF/行尾空白，但拒绝任何改错值（如 localhost、域名后缀篡改）——T-02-10 落地形态"
  - "env 目标值校验只认存在性不认唯一性：.env.production 由用户按 02-03 手册逐字写入（权限保护文件，Claude 不改写），守门为构建期兜底"
  - "cdn-refresh.sh 写两条显式 RefreshObjectCaches 调用而非循环：满足验收对命令形态字面量的计数断言，且逐条输出天然带域名标签"
  - "Admin 产物 js 域名注入抽查用 grep -rq --include='*.js'（本机 BSD grep 实测支持）；H5 按计划只做 index.html 非空断言"

patterns-established:
  - "守门失败路径三要素：非零退出 + [FAIL] 具体缺失项 + 指向 scripts/README.md 对应章节的中文提示"
  - "脚本自定位仓库根（BASH_SOURCE 上溯一级），可从任意目录调用；产物路径在脚本内保持字面量形态供验收 grep"

requirements-completed: [DEPLOY-05]

coverage:
  - id: D1
    description: "生产构建脚本 build-admin.sh / build-h5.sh：守门断言先行（目标值缺失/改错拒绝打包）、npm ci + 既有 npm script 构建、产物 index.html 非空断言、Admin 产物 js 域名注入抽查"
    requirement: DEPLOY-05
    verification:
      - kind: other
        ref: "bash -n 双脚本 → SYNTAX-OK；VITE_BASE_URL/VITE_REQUEST_URL_PREFIX/VITE_API_URL/VITE_API_PREFIX 守门值 grep 计数全 ≥1"
        status: pass
      - kind: other
        ref: "npm run build:h5 / admin-dist/index.html / dist/build/h5/index.html 字面量 grep 计数全 ≥1；LTAI 密钥形态零命中 → NO-SECRET-OK"
        status: pass
      - kind: integration
        ref: "沙盒功能实测：env 缺失 / localhost 错值 / 单值缺失三路径均 exit 1 + 手册提示；目标值齐备（含 CRLF）守门放行且 npm 在守门之后触达"
        status: pass
    human_judgment: false
  - id: D2
    description: "发布脚本 oss-upload.sh / cdn-refresh.sh：前置检查、ossutil64 cp -r -u -f 双 bucket 既定名、双域名 RefreshObjectCaches Directory 级刷新、零凭证、v1 无 profile 形态"
    requirement: DEPLOY-05
    verification:
      - kind: other
        ref: "bash -n 双脚本 → SYNTAX-OK；oss://admin-shop-yang/ 与 oss://h5-shop-yang/ grep 计数 ≥1；cp -r -u -f 计数 =2"
        status: pass
      - kind: other
        ref: "RefreshObjectCaches / --ObjectType Directory 计数 =2、--profile everything 计数 ≥1；LTAI|--access-key-id|--access-key-secret 零命中；oss-upload.sh 无 profile 参数 → V1-SYNTAX-OK"
        status: pass
      - kind: integration
        ref: "实跑 ./scripts/oss-upload.sh：ossutil64 与 ~/.ossutilconfig 探测通过，产物目录缺失正确拦截 exit 1（零云端副作用）；cdn-refresh 沙盒缺 aliyun 正确 exit 1"
        status: pass
    human_judgment: false
  - id: D3
    description: "前端发布端到端链路：用户写入两个 .env.production 目标值后，build-admin → build-h5 → oss-upload → cdn-refresh 四连跑通，https://h5./admin.shop.everythingisnumber.cn 经 CDN 200 可达"
    requirement: DEPLOY-05
    verification: []
    human_judgment: true
    rationale: "D-00 中央约束：Claude 不执行真实 OSS 上传/CDN 刷新，也不改写权限保护的 .env.production；由用户按 02-03 手册执行四连命令并回贴输出，phase 末 UAT 统一收割（计划 <verification> 段明确指定）"

duration: 7min
completed: 2026-09-19
status: complete
---

# Phase 02 Plan 02: 前端发布流水线 Summary

**Admin/H5 本机生产构建（守门断言先行，错值即拒）+ ossutil64 双 bucket 增量上传 + aliyun CLI 双域名目录级 CDN 刷新——四脚本全部入 git、幂等可重跑、命令行零凭证**

## Performance

- **Duration:** 7 min
- **Started:** 2026-09-19T18:38:43Z
- **Completed:** 2026-09-19T18:46:17Z
- **Tasks:** 2
- **Files modified:** 4（全部新建）

## Accomplishments

- `scripts/build-admin.sh`：守门断言先于一切重活——`.env.production` 存在且整行锚定匹配 `VITE_REQUEST_URL_PREFIX=/adminapi` 与 `VITE_BASE_URL=https://api.shop.everythingisnumber.cn`（容忍 CRLF/行尾空白，拒绝 localhost 等错值），缺失即非零退出并指向手册章节；随后 `npm ci` + `npm run build`（仅用既有 script 名）；产物 `admin-dist/index.html` 非空断言 + 产物 js 抽查 API 域名注入
- `scripts/build-h5.sh`：同构守门（`VITE_API_URL=https://api.shop.everythingisnumber.cn` + `VITE_API_PREFIX=/api/`）+ `npm ci` + `npm run build:h5` + `dist/build/h5/index.html` 非空断言
- `scripts/oss-upload.sh`：前置三检（ossutil64 PATH/~/bin 双探测、`~/.ossutilconfig` 存在、产物目录及入口文件非空）→ `ossutil64 cp -r -u -f` 同步 `admin-dist/` → `oss://admin-shop-yang/`、`dist/build/h5/` → `oss://h5-shop-yang/` → 双 bucket `ls index.html` 抽查；v1.7.13 无 profile 参数形态，凭证走默认配置文件，命令行零密钥
- `scripts/cdn-refresh.sh`：`aliyun` + profile `everything` 前置探测 → 两条显式 `RefreshObjectCaches --profile everything --region cn-beijing --ObjectType Directory`（admin/h5 双域名）→ RefreshTaskId 透传打印 + 生效等待提示
- 沙盒/实跑功能验证：守门三失败路径（文件缺失/localhost 错值/单值缺失）全部 exit 1 + 手册提示；守门放行顺序（守门→npm）实测正确；oss-upload 实跑在产物缺失时正确拦截、零云端副作用
- 四脚本 LF/UTF-8、可执行位、`set -euo pipefail` 齐备；LTAI 密钥形态与 `--access-key-id/--access-key-secret` 内联参数 grep 全零命中

## Task Commits

1. **Task 1: 生产构建脚本 build-admin.sh + build-h5.sh（守门断言先行）** - `b798671f` (feat)
2. **Task 2: OSS 上传与 CDN 刷新脚本 oss-upload.sh + cdn-refresh.sh** - `67981208` (feat)

**Plan metadata:** 见下方最终 docs 提交（SUMMARY 自引用，哈希以 git log 为准）

## Files Created/Modified

- `scripts/build-admin.sh` - Admin 生产构建（守门断言 + npm ci + vite build + 产物/注入双重断言）
- `scripts/build-h5.sh` - H5 生产构建（守门断言 + npm ci + uni build:h5 + 产物断言）
- `scripts/oss-upload.sh` - 双 bucket 增量同步（前置三检 + cp -r -u -f + ls 抽查 + P-09 提醒注释）
- `scripts/cdn-refresh.sh` - 双 CDN 加速域名目录级刷新（profile everything + RefreshTaskId 打印 + P-09 提醒注释）

## Decisions Made

- **守门断言用整行锚定正则**：`^值[[:space:]]*$` 形态——BSD grep 实测容忍 CRLF 与行尾空白，但拒绝任何篡改值（`https://api.shop.everythingisnumber.cn.wrong`、localhost 均实测拒绝）。这是 T-02-10（错误 API 地址打进产物）的构建期兜底，比子串匹配严格。
- **env 文件只守不改**：两个 `.env.production` 受本地 secret-handling 权限保护，按计划的权限适配决策由用户按 02-03 手册逐字写入；脚本只做构建期守门校验，不尝试改写。
- **cdn-refresh.sh 用两条显式调用而非循环**：验收要求 `RefreshObjectCaches`/`--ObjectType Directory` 字面量计数 ≥2，显式写法同时使每条输出自带域名标签，用户核对 RefreshTaskId 更直观。
- **Admin 产物注入抽查选 `grep -rq --include='*.js'`**：本机 BSD grep 实测支持 `--include`；`-r` 覆盖 assets 子目录。H5 按计划规格只做 index.html 非空断言，未自加注入抽查（保持计划边界）。

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 2 - Missing Critical] oss-upload.sh 产物检查加强为「目录存在 + 入口 index.html 非空」**
- **Found during:** Task 2（oss-upload.sh 前置检查设计）
- **Issue:** 计划规格为「两个产物目录存在」。仅查目录存在时，空目录/残缺产物会经 `-f`（免确认）直接覆盖上传，发布半成品且无报错
- **Fix:** 两个产物目录各追加 `[ -s .../index.html ]` 非空断言，失败提示重新执行对应 build 脚本
- **Files modified:** scripts/oss-upload.sh
- **Verification:** 实跑 `./scripts/oss-upload.sh`：前置探测（ossutil64/凭证）通过后，产物缺失正确拦截 exit 1，零云端副作用
- **Committed in:** `67981208`（Task 2 提交）

**2. [Rule 1 - Bug] oss-upload.sh 注释含 `--profile` 字面量致验收 grep 误报**
- **Found during:** Task 2 验证（`! grep -c -- '--profile' scripts/oss-upload.sh` 输出 1，期望 0）
- **Issue:** 注释「ossutil64 v1.7.13 无 --profile 形态」中的参数字面量被验收 grep 命中，误判为误用 2.0 语法（与 02-01 push-code.sh `--delete` 注释同类问题）
- **Fix:** 注释改写为「无 profile 选择参数形态（勿照抄 2.0 文档）」，警示语义完整保留，参数字面量移除
- **Files modified:** scripts/oss-upload.sh
- **Verification:** 复跑 grep 输出 0 → V1-SYNTAX-OK；bash -n 仍通过
- **Committed in:** `67981208`（Task 2 提交）

---

**Total deviations:** 2 auto-fixed（1 missing critical + 1 bug-验证命令兼容性）
**Impact on plan:** 均为发布安全性与验收兼容性修正，零行为回退；无范围蔓延。

## Issues Encountered

- 无其他问题。BSD grep 行为（`--include` 支持、锚定正则 CRLF 容忍、错值拒绝）已在写脚本前实测定案，未返工。

## Authentication Gates

None - D-00 中央约束：本 plan 不触达任何真实云操作；ossutil64/aliyun CLI 凭证探测仅做存在性检查，未执行实际上传/刷新。

## User Setup Required

None - 无 USER-SETUP.md（计划无 user_setup frontmatter）。两个 `.env.production` 目标值写入、OSS 静态托管四项、CDN 域名与证书均为用户操作，由 02-03 手册逐字承载。

## Next Phase Readiness

- **02-03（部署手册）可直接开始**，本 plan 固化的手册引用约定：
  - 守门失败提示统一指向「scripts/README.md 前端构建章节」与「前端发布章节」——手册必须包含这两个章节名，逐字给出四行 env 目标值（Admin：`VITE_REQUEST_URL_PREFIX=/adminapi`、`VITE_BASE_URL=https://api.shop.everythingisnumber.cn`；Uniapp：`VITE_API_URL=https://api.shop.everythingisnumber.cn`、`VITE_API_PREFIX=/api/`）
  - P-09 SPA 托管四项（默认首页/默认 404 页均 index.html、错误文档响应码 200、子目录首页不开通）的提醒注释已内置于 oss-upload.sh 与 cdn-refresh.sh，手册 OSS 章节承载逐条步骤
  - 凭证前置：`~/.ossutilconfig`（D-15）与 `aliyun configure --profile everything`（D-16）的配置步骤入手册前端发布章节
- **移交 phase 末 UAT 的 human-check 项**（计划指定统一收割）：
  1. 用户写入两个 .env.production 目标值后执行 `./scripts/build-admin.sh` 与 `./scripts/build-h5.sh`：构建成功、产物目录生成、末尾注入抽查通过；产物 js 可 grep 到 api.shop.everythingisnumber.cn
  2. `./scripts/oss-upload.sh`：输出显示双 bucket 增量同步统计与 index.html 抽查命中
  3. `./scripts/cdn-refresh.sh`：打印两个 RefreshTaskId；数分钟后无痕窗口访问 https://h5.shop.everythingisnumber.cn/ 与 https://admin.shop.everythingisnumber.cn/ 均 200
- **DEPLOY-05 共享 ID 注意**：02-03 同样声明 DEPLOY-05，按共享 ID 门规本 plan 完成不将其标记 Complete，待 02-03 完成后由末位 plan 标记。
- **无阻塞项。**

## Self-Check: PASSED

- 全部 4 个 key-files 经 `[ -f ]` 验证存在于磁盘（FOUND ×4）
- 两个任务提交 `b798671f`/`67981208` 经 `git log --oneline --all` 验证存在（FOUND ×2）
- `commits: 2` 从 ledger（`plan_head_before: 05b91f70`）经 `git rev-list --count` 实测，与 Task Commits 表一致
- `git status --porcelain -- scripts/` 为空：本 plan 全部产物已提交，无遗漏未跟踪文件
- 计划 `<verification>` 全部 automated 条目（bash -n、守门值/命令形态/bucket 名/域名/profile grep 断言、密钥形态与内联参数零命中、v1 无 profile）通过；实跑验证条目按计划设计移交 phase 末 UAT

---
*Phase: 02-docker*
*Completed: 2026-09-19*
