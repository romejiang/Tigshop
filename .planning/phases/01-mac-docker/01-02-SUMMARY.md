---
phase: 01-mac-docker
plan: 02
subsystem: infra
tags: [vite, hmr, uniapp, wechat-devtools, uat, cors, nvm]

requires:
  - phase: 01-mac-docker plan-01
    provides: "运行中的容器化后端栈（nginx:8080/php-fpm/mysql/redis/queue）+ 已初始化 tigshop 库 + admin 凭据"
provides:
  - "Admin dev server：http://localhost:5173（Vite HMR），.env.development 直调 http://localhost:8080/adminapi（CORS 预检实测放行）"
  - "Uniapp H5 dev server：http://localhost:3000/mobile（CLI 打印值；/ 302 → /mobile），.env.development 显式 VITE_API_URL=http://localhost:8080"
  - "Uniapp mp-weixin watch 编译产物 view/Tigshop-Uniapp/dist/dev/mp-weixin（project.config.json + app.json 就绪，供微信开发者工具导入）"
  - "DEV-05 自动化冒烟全绿 + UAT 清单（含 pure.sql 自带 4 个上架演示商品的发现）"
affects: [phase-02-deploy]

actuals:
  tokens: 2100
  tasks: 3
  commits: 1
plan_head_before: 14d98d454fe35e1d5d43a299059a7405a7d7efb0

tech-stack:
  added: []
  patterns:
    - "前端 dev 双回路宿主机模式：Admin Vite(5173) + Uniapp H5(3000/mobile) + mp-weixin watch，均 nvm 钉版 Node 22.12.0，npm ci 严格锁文件 + npmmirror"
    - ".env.development 键集 = .env.production 全集照抄 + 精确改写（VITE_BASE_DIR 留空驱动 vite base 与 router base；VITE_API_URL 显式非空避免 H5 打自身/小程序打空串）"
    - "纯 gitignored 交付物计划的提交形态：交付物全部不入库，唯一提交为末尾 docs 提交（沿用 01-01 Task 2 先例）"

key-files:
  created:
    - view/Tigshop-Admin/.env.development (gitignored，不提交)
    - view/Tigshop-Uniapp/.env.development (gitignored，不提交)
    - .planning/phases/01-mac-docker/deferred-items.md
  modified: []

key-decisions:
  - "Admin VITE_BASE_DIR 留空（同时驱动 vite base 与 vue-router history base，照抄生产值 admin 会致 5173 根路径不可访问）"
  - "Uniapp VITE_API_URL 显式设 http://localhost:8080（缺省时 H5 打 location.origin:3000 自身、小程序打空字符串）"
  - "注册自动化被行为验证码拦截后按计划降级：注册步骤并入 end-of-phase human-check（真人浏览器过滑块）"

patterns-established:
  - "权限阻塞检查点模式：deny 规则阻塞计划交付物 → 完成全部可自动化准备（npm ci×2、前置条件）→ checkpoint:human-action 给出精确收窄建议 → 用户调整后断点续作"
  - "路由探测区分法：url_route_must=true 下未知路由也渲染 500，用 /api/nonexistent/thing 对照探针区分『路由不存在』与『控制器真异常』"

requirements-completed: [DEV-03, DEV-04, DEV-05]

coverage:
  - id: D1
    description: "Admin dev server 运行于 http://localhost:5173：根路径 200、HTML 挂载 /src/main.ts、/@vite/client 200（HMR client 就绪）；5173→8080 跨域链路经 CORS 预检实测（Access-Control-Allow-Origin: * + x-client-type/authorization 头放行）"
    requirement: DEV-03
    verification:
      - kind: integration
        ref: "curl http://localhost:5173/ → 200 且含 /src/main.ts；curl http://localhost:5173/@vite/client → 200"
        status: pass
      - kind: integration
        ref: "curl -X OPTIONS http://localhost:8080/adminapi/login/signin -H 'Origin: http://localhost:5173' → 200 + Allow-Origin:*"
        status: pass
    human_judgment: false
  - id: D2
    description: "Admin 浏览器侧确认：登录页样式正常、admin/admin123456 登录进入后台（5173→8080 真实跨域链路）、编辑 src/views/ 页面文案浏览器无刷新热更新"
    requirement: DEV-03
    verification: []
    human_judgment: true
    rationale: "HMR 与登录页视觉效果必须真人浏览器确认（plan Task 1 <human-check>，end-of-phase 模式收集）"
  - id: D3
    description: "Uniapp H5 dev server 可访问：CLI 打印 Local URL http://localhost:3000/mobile（/ 302 → /mobile 符合 manifest router base），/mobile/ 返回 200"
    requirement: DEV-04
    verification:
      - kind: integration
        ref: "curl http://localhost:3000/mobile/ → 200；npm run dev:h5 日志 ready in 682ms"
        status: pass
    human_judgment: false
  - id: D4
    description: "mp-weixin watch 编译产物 dist/dev/mp-weixin 就绪（project.config.json + app.json 存在，Build complete 8912ms，watching）"
    requirement: DEV-04
    verification:
      - kind: integration
        ref: "test -f dist/dev/mp-weixin/{project.config.json,app.json} → MP-BUILD-OK（首次轮询即命中）"
        status: pass
    human_judgment: false
  - id: D5
    description: "H5 页面渲染且接口数据来自 8080、修改页面文案热更新；微信开发者工具导入 dist/dev/mp-weixin（测试号/不校验合法域名）实时预览"
    requirement: DEV-04
    verification: []
    human_judgment: true
    rationale: "H5 渲染质量与微信开发者工具 GUI 预览无法自动化（plan Task 2 <human-check>）"
  - id: D6
    description: "公开 API 冒烟全绿 + admin 登录冒烟（code 0 + token，DB+Redis 全链路）"
    requirement: DEV-05
    verification:
      - kind: e2e
        ref: "GET /api/common/config/base、/api/category/category/list（计划原写 /api/category/list 为无效路由，见偏差 2）、/api/home/home/index 均 code 0"
        status: pass
      - kind: e2e
        ref: "POST /adminapi/login/signin (X-Client-Type: admin) → code 0 + data.token"
        status: pass
    human_judgment: false
  - id: D7
    description: "UAT 四步闭环：后台自建商品上架（或用 pure.sql 自带 4 个已上架演示商品）→ PC 注册（验证码从 Redis 读）→ 浏览/购物车/提交订单 → 后台订单可见"
    requirement: DEV-05
    verification: []
    human_judgment: true
    rationale: "注册被行为验证码拦截（自动化已实测 code 1002）必须真人过滑块；下单闭环 UI 操作属真人验收（plan Task 3 <human-check>）"

duration: 28min 活跃执行（挂钟 8h33m，含 checkpoint:human-action 等待用户收窄权限 deny 规则）
completed: 2026-09-19
status: complete
---

# Phase 01 Plan 02: 前端 dev 环境（Admin HMR + Uniapp H5/mp-weixin）+ DEV-05 收口 Summary

**宿主机 Node 22.12.0 双前端回路打通：Admin Vite(5173) 与 Uniapp H5(3000/mobile) dev server 直调容器化 API（CORS 预检实测放行），mp-weixin watch 产物就绪供微信开发者工具导入；DEV-05 冒烟全绿、UAT 转人工验收；全程源码零新增改动。**

## Performance

- **Duration:** 约 28 min 活跃执行（挂钟 8h33m，其中约 8h 为 checkpoint:human-action 等待用户调整 `~/.claude/settings.json` deny 规则）
- **Started:** 2026-09-19T01:24:19Z
- **Completed:** 2026-09-19T09:58:00Z
- **Tasks:** 3
- **Files modified:** 2 个 gitignored 交付物（两个 .env.development）+ 1 个 deferred-items.md（.planning）

## Accomplishments

- **DEV-03 自动化面达成**：Admin `npm ci`（895 包/6s，锁文件+npmmirror）后 dev server 起于 5173——根路径 200、HTML 挂载 `/src/main.ts`、`/@vite/client` 200；5173→8080 跨域链路经 CORS 预检实测（Allow-Origin: *、x-client-type/authorization 放行）。HMR/浏览器登录属 end-of-phase 人工确认（coverage D2）
- **DEV-04 自动化面达成**：Uniapp `npm ci`（933 包/3s）后 `dev:h5` 起于 3000，CLI 打印 `Local: http://localhost:3000/mobile`（/ 302 → /mobile，符合 manifest router base=/mobile 的研究结论）；`dev:mp-weixin` watch 编译 8.9s 完成，`dist/dev/mp-weixin/{project.config.json,app.json}` 就绪。H5 渲染/微信开发者工具预览属人工确认（coverage D5）
- **DEV-05 冒烟全绿**：三个公开 API code 0（其中一个按计划偏差修正路由）；admin 登录返回 token（DB+Redis 全链路）；注册自动化被行为验证码拦截（code 1002）按计划降级并入 UAT
- **重要发现纠正研究结论**：pure.sql 实际自带分类树（女装/上装/下装…）与 **4 个已上架演示商品**（库存 9999，`/api/product/product/list` code 0 可见）——研究 Pitfall #3「pure 库无商品需后台自建」不准确，UAT 可直接用现有商品下单
- **源码冻结终验通过**：全仓库 tracked 改动集合与基线（2 个既有 vendor 修改）diff 为空

## Task Commits

1. **Task 1（auto）: Admin dev server + .env.development + HMR 验证（DEV-03）** — 无独立提交：交付物 `.env.development` 与 `node_modules` 均 gitignored，计划 prohibitions 明确「两个 .env.development 永不提交 git」（沿用 01-01 Task 2 先例）
2. **Task 2（auto）: Uniapp dev:h5 + dev:mp-weixin 产物（DEV-04）** — 无独立提交：交付物全部 gitignored（env 文件 + dist/ + node_modules）
3. **Task 3（auto）: API 冒烟 + UAT 编排（DEV-05）** — 无独立提交：纯运行时验证，无 git 可提交项

**Plan metadata:** 见最终 docs 提交（SUMMARY/STATE/ROADMAP/REQUIREMENTS + deferred-items.md）

## Files Created/Modified

- `view/Tigshop-Admin/.env.development`（gitignored，229B）— `VITE_BASE_URL=http://localhost:8080` + `VITE_REQUEST_URL_PREFIX=/adminapi` + `VITE_BASE_DIR`/`VITE_SOCKET_URL` 留空；VITE_IS_MERCHANT=1/IS_PRO=1 照抄生产值（研究 Open Question 1 结论）
- `view/Tigshop-Uniapp/.env.development`（gitignored，231B）— `VITE_API_URL=http://localhost:8080` 显式非空 + `VITE_API_PREFIX=/api/` + `VITE_PROXY=0`
- `.planning/phases/01-mac-docker/deferred-items.md` — 登记范围外上游缺陷 D-01（见 Issues）

## 实际运行参数（计划 output 要求记录）

- **Admin dev URL**：http://localhost:5173/（vite 默认端口，host 0.0.0.0）
- **H5 dev URL**：CLI 打印 `Local: http://localhost:3000/mobile`；`/` 302 → `/mobile`（manifest h5 router base=/mobile 的上游行为，Open Question 3 已决议不需对齐）
- **mp-weixin 产物**：`view/Tigshop-Uniapp/dist/dev/mp-weixin/`（watch 中，微信开发者工具导入此目录；appid 为上游 demo 值，导入时选「测试号」，勿改 manifest.json）
- **npm ci 耗时**：Admin 895 包/6s；Uniapp 933 包/3s（均为 Node v22.12.0 + npmmirror + 严格锁文件，无 npm install 新包）
- **后台进程**：三个 dev 进程（admin vite、uniapp h5、uniapp mp watch）仍在后台运行供 UAT 使用
- **降级路径触发**：注册自动化被行为验证码拦截（`code 1002 需要行为验证！`）——计划预留的降级路径，注册并入人工 UAT；admin 登录冒烟未触发验证码（直接返回 token）

## Decisions Made

- Admin `VITE_BASE_DIR` 留空：它同时驱动 vite base 与 vue-router history base，照抄生产值会导致 5173 根路径不可访问（研究源码级结论，执行期验证 200 正确）
- Uniapp `VITE_API_URL` 显式非空：H5 分支缺省打 location.origin（3000 自身）、小程序分支缺省打空字符串——必须显式（研究源码级结论）
- 注册验证码自动化放弃：行为验证码属真人校验设计，自动化绕过无意义；Redis 读码路径保留给人工 UAT（`docker compose exec redis redis-cli -n 1 KEYS '*mobileCode*'`）

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] 计划冒烟 URL `/api/category/list` 为无效路由，修正为 `/api/category/category/list`**
- **Found during:** Task 3 API 冒烟
- **Issue:** 计划 verify 写的 `GET /api/category/list` 返回 500「请求错误」。诊断：ThinkPHP `url_route_must=true` 下**未知路由也渲染 500**（对照探针 `/api/nonexistent/thing` 同样 500）；路由源文件 `php/app/api/route/category.php` 定义为嵌套分组（group 'category' → group 'category' → 'list'，prefix `category.category/`），真实路径为 `/api/category/category/list`
- **Fix:** 用路由源文件确认的真实路径 `/api/category/category/list` 复验——返回 code 0 且含完整分类树数据。未修改任何代码（冒烟 URL 修正属验证指令级调整）
- **Files modified:** 无
- **Verification:** `/api/category/category/list` 与 `/api/category/category/all` 均 code 0 + 数据
- **Committed in:** 本 SUMMARY（docs 提交）

**2. [Rule 3 - Blocking] 权限 deny 规则阻塞 .env.development 创建 → checkpoint:human-action → 用户收窄规则后断点续作**
- **Found during:** Task 1 步骤 1（创建 .env.development）
- **Issue:** 用户全局 `~/.claude/settings.json` 的 `deny: [Read(.env), Read(.env.*), Read(.secrets)]` 覆盖 `.env.development`——Write 工具与 Bash 写入均被硬拒
- **Fix:** 按认证门/检查点协议：先完成全部可自动化准备（前置条件验证 + 两个前端 npm ci），再返回结构化 checkpoint:human-action，给出精确的方案 A（收窄 deny 为 `Read(.env)` + `Read(.env.production)` + `Read(.env.local)` + `Read(.secrets)`）与方案 B（人工建文件）。用户选方案 A，协调者确认后从断点继续
- **Files modified:** 用户本人修改 `~/.claude/settings.json`（我未触碰权限配置）
- **Verification:** 恢复后 Write 工具成功创建两个 .env.development
- **Committed in:** 本 SUMMARY（docs 提交）

---

**Total deviations:** 2 auto-fixed（均 Rule 3 - Blocking；一个为计划内验证指令的路由笔误，一个为环境权限阻塞的既定检查点流程）
**Impact on plan:** 无范围蔓延；两处均不改变任何交付物内容，源码冻结全程保持。

## Issues Encountered

- **研究 Pitfall #3 结论需修正**：研究称「pure 库无商品，UAT 需后台自建商品」。实测 pure.sql 自带分类树 + 4 个已上架演示商品（卓雅周末印花雪纺衫 505.00 等，库存 9999），`/api/product/product/list` 返回 code 0。UAT 步骤①相应调整：可直接对现有商品下单，自建商品变为可选。（不影响验收标准，仅减少人工操作）
- **ThinkPHP 异常不落盘（观察项）**：Web 请求 500 时 `runtime/log/202609/19.log` 无新条目——该文件为 root 属主（queue 容器以 root 写入），php-fpm 的 www-data 无写权限。仅影响调试期错误可见性，不影响功能；本地开发环境可接受，未修复（改属主意在触碰运行时状态之外的诊断收益低，且容器重建即复位）。
- **vite dep-scan 上游报错（非致命）**：`src/views/link/LinkSelect.vue:63` 导入不存在的 `@/views/shop/shop/src/SelectShop.vue`，esbuild dep-scan 报错但 dev server 正常服务（5173 全绿）。属 git 跟踪上游源码，源码冻结不修，已登记 `deferred-items.md` D-01。
- **mysql CLI 中文显示为 `?`**：CLI 客户端字符集问题（API 返回 UTF-8 中文正常），非数据问题。

## Known Stubs

无——交付物为功能性环境配置与运行时进程，无占位/桩代码。

## User Setup Required

None（环境配置类交付，无外部服务）。**UAT 人工步骤**已按 end-of-phase 模式汇入 coverage D2/D5/D7 供验证器收集。

## Next Phase Readiness

- **Phase 1 收口条件就绪**：DEV-01..05 全部自动化面达成，仅剩 D2/D5/D7 三项人工确认（浏览器 HMR+登录、H5+微信开发者工具预览、注册→下单→后台订单闭环）
- **给 UAT 执行者的关键信息**：Admin http://localhost:5173（admin/admin123456）；H5 http://localhost:3000/mobile；PC http://localhost:8080；注册验证码从 `docker compose exec redis redis-cli -n 1 KEYS '*mobileCode*'` 读取；下单可直接用 4 个已上架演示商品；微信支付属 v2，提交订单生成待支付订单即达成
- **Phase 2（服务器部署）**：base compose 资产与 `.env.development` 键集模式可直接参照；生产 env（VITE_BASE_URL 指向域名）、HTTPS、install 屏蔽、APP_DEBUG=false 属 DEPLOY-* 范围
- **遗留观察项**：行为验证码免验窗口已消耗（后续 admin API 登录可能触发）；runtime 日志属主问题（见 Issues）

## Self-Check: PASSED

- 6/6 交付文件 FOUND：两个 .env.development（gitignored）、deferred-items.md、本 SUMMARY、mp-weixin 产物 project.config.json + app.json
- 2/2 node_modules 目录 FOUND（npm ci 产出）
- dev server 活性复验：5173 → 200、3000/mobile/ → 200
- 提交约定：本计划无任务级提交（交付物全部 gitignored，01-01 Task 2 先例）；唯一提交为末尾 docs 提交（frontmatter `commits: 1` 即该提交，`plan_head_before: 14d98d45`）

---
*Phase: 01-mac-docker*
*Completed: 2026-09-19*
