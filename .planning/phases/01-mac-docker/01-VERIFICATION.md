---
phase: 01-mac-docker
verified: 2026-09-19T10:24:21Z
status: human_needed
score: 5/8 must-haves verified
covered_files:
  - .planning/REQUIREMENTS.md
  - .planning/phases/01-mac-docker/01-01-PLAN.md
  - .planning/phases/01-mac-docker/01-01-SUMMARY.md
  - .planning/phases/01-mac-docker/01-02-PLAN.md
  - .planning/phases/01-mac-docker/01-02-SUMMARY.md
  - .planning/phases/01-mac-docker/01-SKELETON.md
  - docker-compose.override.yml
  - docker-compose.yml
  - docker/nginx/default.conf
  - docker/php/Dockerfile
  - docker/php/zz-dev.ini
covered_digest: "v1:sha256:c295d521e834904e4d36e460171739aad5761066ed838bfff9cecf1d13f76063"
behavior_unverified: 3
overrides_applied: 0
behavior_unverified_items:
  - truth: "DEV-03: 修改 Admin 前端 Vue/TS 文件后浏览器热更新（HMR）"
    test: "浏览器打开 http://localhost:5173/ 用 admin/admin123456 登录后台；编辑 view/Tigshop-Admin/src/views/ 下任一页面可见文案并保存；确认后改回"
    expected: "登录成功进入后台（证明 5173→8080/adminapi 跨域链路真实可用）；保存后浏览器无刷新热更新"
    why_human: "HMR 是文件变更→浏览器无刷新更新的运行时状态转换，@vite/client 200 只证明 HMR 客户端就绪，不能证明更新真实到达浏览器；登录页视觉与交互需真人确认（plan Task 1 既定 human-check）"
  - truth: "DEV-04: Uniapp 修改后 H5 实时编译热更新；小程序产物在微信开发者工具中实时预览"
    test: "① 浏览器打开 http://localhost:3000/mobile，确认商城首页渲染且 DevTools Network 中 /api/ 请求指向 localhost:8080 且 200；修改 src/pages/ 任一页面文案观察 H5 热更新后改回；② 微信开发者工具导入 view/Tigshop-Uniapp/dist/dev/mp-weixin（appid 选「测试号」，勾选「不校验合法域名」）"
    expected: "H5 首页渲染、接口数据来自 8080、文案热更新；微信开发者工具首页渲染且真实请求 localhost:8080/api 成功"
    why_human: "H5 渲染质量与微信开发者工具 GUI 预览无法自动化（GUI 绑定，plan Task 2 既定 human-check）"
  - truth: "DEV-05（走通部分）: 注册 → 浏览商品 → 下单 → 后台管理全流程在本地走通"
    test: "① 后台（http://localhost:5173 或 http://localhost:8080/admin/）admin/admin123456 登录，可直接使用 pure.sql 自带 4 个已上架演示商品（或自建商品）；② PC 端 http://localhost:8080 注册新账号（过滑块行为验证；短信验证码从 `docker compose exec redis redis-cli -n 1 KEYS '*mobileCode*'` 找到对应 key 后 GET 读取）；③ 浏览商品详情 → 加入购物车 → 提交订单（支付属 v2，生成待支付订单即达成）；④ 后台订单管理确认订单可见且金额/商品正确"
    expected: "注册成功、订单提交成功、后台可见该订单"
    why_human: "注册被行为验证码拦截（实测 code 1002，真人滑块设计，自动化绕过无意义）；下单闭环为 UI 操作属真人验收（plan Task 3 既定 human-check）"
human_verification:
  - test: "浏览器打开 http://localhost:5173/，用 admin / admin123456 登录；编辑 view/Tigshop-Admin/src/views/ 下任一页面可见文案并保存，观察后改回"
    expected: "登录页样式正常、登录成功进入后台；保存后浏览器无刷新热更新"
    why_human: "HMR 状态转换与后台登录视觉效果需真人浏览器确认（DEV-03）"
  - test: "浏览器打开 http://localhost:3000/mobile 确认首页渲染且接口数据来自 8080；修改 src/pages/ 文案观察热更新后改回；微信开发者工具导入 view/Tigshop-Uniapp/dist/dev/mp-weixin（测试号 + 不校验合法域名）"
    expected: "H5 渲染正常、热更新生效；微信开发者工具实时预览成功并真实请求 8080/api"
    why_human: "H5 渲染质量与微信开发者工具 GUI 预览无法自动化（DEV-04）"
  - test: "走完 UAT 四步：后台确认演示商品上架 → PC 端注册（验证码从 Redis 读：docker compose exec redis redis-cli -n 1 KEYS '*mobileCode*'）→ 浏览/加购/提交订单 → 后台订单管理确认订单"
    expected: "注册成功、订单提交成功（待支付态即达成）、后台可见订单"
    why_human: "注册行为验证码需真人过滑块；下单为端到端 UI 业务闭环（DEV-05）"
---

# Phase 1: 本地 Mac Docker 开发环境 Verification Report

**Phase Goal:** 开发者在 Mac 上一条命令启动完整 Tigshop 开发环境，改代码实时生效，本地全流程可走通
**Verified:** 2026-09-19T10:24:21Z
**Status:** human_needed
**Re-verification:** No — initial verification
**Verification mode:** 对运行中的真实环境实测（live probes），非仅文件静态检查

## Goal Achievement

### Observable Truths

| # | Truth | Status | Evidence |
|---|-------|--------|----------|
| 1 | DEV-01: 一条 `docker compose up` 启动 Nginx+PHP-FPM+MySQL 8.0+Redis 7 全套容器，通过安装向导环境硬性检测 | ✓ VERIFIED | `docker compose ps` 五服务全部 running（mysql healthy，Up 9 hours）；容器内 php -m 含 bcmath/gd/mysqli/pdo_mysql/redis/zip 全部 6 个硬性扩展；安装已成功完成（向导环境检测全绿是安装通过的前置，且 01-01 执行记录 17 项全绿） |
| 2 | DEV-02: 修改 PHP 文件后刷新即生效，无需重建镜像或重启容器 | ✓ VERIFIED | **行为级实测通过**：写入 `php/public/__devprobe.php`(v1) → curl 返回 v1；改写为 v2 → 第一次 curl 即返回 v2；探针已删除。容器内 `opcache.revalidate_freq=0`、`validate_timestamps=1` 实测确认 |
| 3 | DEV-05（安装部分）: 安装向导完成初始化，pure.sql 导入、.env/install.lock 生成、admin 可登录 | ✓ VERIFIED | DB 实测 168 行 SHOW TABLES（167 表+表头，≥100）；`admin_user` admin_id=1 username=admin；`php/.env` 存在且 [DB] HOST=mysql/NAME=tigshop、[REDIS] HOST=redis；`php/install.lock` 存在 |
| 4 | `http://localhost:8080/`、`/admin/`、`/mobile/` 均返回 200 | ✓ VERIFIED | 实测 200 / 200 / 200 |
| 5 | POST /adminapi/login/signin 返回 code 0 与 token（DB+Redis 全链路） | ✓ VERIFIED | 实测 code 0 且 data.token 存在（接口内部写 Cache，证明 Redis 链路通） |
| 6 | DEV-03: Admin dev server 运行于 5173，经 VITE_BASE_URL 直调 8080/adminapi，修改文件浏览器热更新 | ⚠️ PRESENT_BEHAVIOR_UNVERIFIED | 已验证：5173 返回 200、HTML 挂载 /src/main.ts、/@vite/client 200（HMR 客户端就绪）、CORS 预检实测 200 + Allow-Origin:* + x-client-type/authorization 放行、.env.development 值正确（VITE_BASE_URL=http://localhost:8080、VITE_BASE_DIR 空）。未验证：浏览器侧 HMR 状态转换 → 人工项 #1 |
| 7 | DEV-04: Uniapp dev 模式运行，H5 于 3000 实时编译热更新，mp-weixin 产物可供微信开发者工具实时预览 | ⚠️ PRESENT_BEHAVIOR_UNVERIFIED | 已验证：http://localhost:3000/mobile/ 返回 200（/ 302 → /mobile 符合 manifest router base）、dist/dev/mp-weixin/{project.config.json,app.json} 存在且为 watch 中新（今日 17:47）、.env.development 值正确（VITE_API_URL=http://localhost:8080 显式非空）。未验证：H5 热更新与微信开发者工具 GUI 预览 → 人工项 #2 |
| 8 | DEV-05（走通部分）: 注册 → 浏览商品 → 下单 → 后台管理全流程走通 | ⚠️ PRESENT_BEHAVIOR_UNVERIFIED | 已验证（自动化面）：/api/common/config/base、/api/category/category/list、/api/home/home/index、/api/product/product/list 全部 code 0（商品接口含 4 条已上架演示商品，支撑下单步骤）；admin 登录 code 0+token。注册自动化实测被行为验证码拦截（code 1002，与 SUMMARY 记录一致，属 plan 既定降级路径）；Redis mobileCode 通道存在（实测产生 accessTimes:mobileCode key）。注册/下单 UI 闭环 → 人工项 #3 |

**Score:** 5/8 truths verified（3 项 present + wired，行为待人工确认）

### Required Artifacts

| Artifact | Expected | Status | Details |
|----------|----------|--------|---------|
| `docker-compose.yml` | 环境无关 base：五服务、named volumes、mysql healthcheck | ✓ VERIFIED | 53 行；含 MYSQL_DATABASE: tigshop；无 ports: 字段（0 处）；`docker compose config --quiet` 渲染合法 |
| `docker-compose.override.yml` | 本地开发项：bind mount ×3、zz-dev.ini、端口 | ✓ VERIFIED | 28 行；`${HTTP_PORT:-8080}:80`、`127.0.0.1:${MYSQL_PORT:-3307}:3306`、`127.0.0.1:${REDIS_PORT:-6380}:6379`；实测绑定 127.0.0.1:3307 / 127.0.0.1:6380 / 0.0.0.0:8080 |
| `docker/php/Dockerfile` | php:8.3-fpm + 扩展 + pecl redis，无 composer 无 COPY | ✓ VERIFIED | 15 行；FROM php:8.3-fpm；bcmath/gd/mysqli/pdo_mysql/zip + pecl redis；0 处 composer；无 COPY 指令（仅第 3 行禁止性注释） |
| `docker/php/zz-dev.ini` | opcache.revalidate_freq=0 等开发参数 | ✓ VERIFIED | 8 行；revalidate_freq=0 + validate_timestamps=1 + memory/upload/post 限制；容器内 ini_get 实测 = 0 |
| `docker/nginx/default.conf` | 官方伪静态 + fastcgi_pass php:9000 | ✓ VERIFIED | 46 行；`location ~ ^/(api\|adminapi\|im)` rewrite 块在 29 行、fastcgi_pass php:9000 在 40 行；root /var/www/html/public |
| `php/.env` | 向导生成 + [REDIS] HOST 修正（gitignored） | ✓ VERIFIED | 存在；[DB] HOST = mysql / NAME = tigshop / USER = tigshop；[REDIS] HOST=redis / PORT=6379 / SELECT = 1；git check-ignore 命中 php/.gitignore:2；git ls-files 确认未跟踪 |
| `php/install.lock` | 向导生成（untracked） | ✓ VERIFIED | 存在（67B）；git ls-files 确认未跟踪；重访 step=1 返回「已安装」(errcode -1) 自锁生效 |
| `view/Tigshop-Admin/.env.development` | VITE_BASE_URL=http://localhost:8080 等 | ✓ VERIFIED | 存在（229B）；VITE_BASE_URL / VITE_REQUEST_URL_PREFIX=/adminapi / VITE_BASE_DIR 空值三项实测正确；gitignored（.gitignore:21） |
| `view/Tigshop-Uniapp/.env.development` | VITE_API_URL=http://localhost:8080 显式非空 | ✓ VERIFIED | 存在（231B）；VITE_API_URL / VITE_API_PREFIX=/api/ 实测正确；gitignored（.gitignore:14） |
| `view/Tigshop-Uniapp/dist/dev/mp-weixin/` | watch 编译产物（project.config.json + app.json） | ✓ VERIFIED | 两文件存在，mtime 今日 17:47（watch 进程活跃产出） |

### Key Link Verification

| From | To | Via | Status | Details |
|------|----|-----|--------|---------|
| nginx | php:9000 | fastcgi（两容器同挂 /var/www/html） | ✓ WIRED | 页面与 API 均经该链路实测 200；热加载探针经 nginx→php-fpm 返回新内容（SCRIPT_FILENAME 一致性成立） |
| install hook | wizard | `^/(api\|adminapi\|im)` rewrite → index.php?s=$1 | ✓ WIRED | 安装已实际完成（向导全程经 /api/install/index 驱动），重访返回「已安装」自锁 |
| MySQL | tigshop 库 | MYSQL_DATABASE=tigshop 预建 | ✓ WIRED | tigshop 库 167 表在位，tigshop 用户可直连查询 |
| .env [REDIS] | redis 容器 | HOST=redis 段内修正 | ✓ WIRED | 实测 [REDIS] HOST=redis（本仓库 .example.env 无空格格式使上游 bug 不显现，向导自写正确）；queue/admin 登录的 Cache 写入证明 Redis 连通 |
| queue | think queue:listen | 复用 php 镜像 | ✓ WIRED | Up 9 hours 稳定；RestartCount=14 全部为 .env 生成前 crash-loop 时期（计划预期行为），安装后零重启 |
| Admin 5173 | 8080/adminapi | VITE_BASE_URL + VITE_REQUEST_URL_PREFIX | ✓ WIRED | env 值正确 + CORS 预检实测放行（Allow-Origin: *、x-client-type/authorization 在 Allow-Headers 中） |
| Uniapp 3000 | 8080/api | import.meta.env.VITE_API_URL | ✓ WIRED | env 显式非空；H5 /mobile/ 200 |
| CORS | 后端中间件 | Access-Control-Allow-Origin: * | ✓ WIRED | OPTIONS 预检实测 200，不依赖 vite proxy（配置中已注释的既定设计） |

### Data-Flow Trace (Level 4)

| Artifact | Data Variable | Source | Produces Real Data | Status |
|----------|---------------|--------|--------------------|--------|
| /api/common/config/base | 商城配置 | ThinkORM → MySQL tigshop 库 | 是（code 0 + 真实配置数据） | ✓ FLOWING |
| /api/product/product/list | 商品列表 | MySQL（pure.sql 导入的 4 条演示商品） | 是（code 0，records=4） | ✓ FLOWING |
| /api/category/category/list | 分类树 | MySQL（pure.sql 分类数据） | 是（code 0） | ✓ FLOWING |
| /adminapi/login/signin | token + Cache 写入 | MySQL admin_user + Redis | 是（code 0 + token） | ✓ FLOWING |
| Admin 5173 页面 | API 数据 | 运行时经 8080/adminapi（CORS） | 链路就绪（浏览器渲染属人工确认） | ✓ FLOWING（链路） |
| Uniapp 3000 页面 | API 数据 | 运行时经 8080/api | 链路就绪（渲染属人工确认） | ✓ FLOWING（链路） |

### Behavioral Spot-Checks

| Behavior | Command | Result | Status |
|----------|---------|--------|--------|
| DEV-02 改码刷新生效 | 探针文件 v1→v2 改写 + curl ×2 | first=verify-probe-v1 second=verify-probe-v2，首请求即新内容 | ✓ PASS |
| 五服务运行 | `docker compose ps` | mysql(healthy)/nginx/php/queue/redis 全 running，Up 9h | ✓ PASS |
| Shop API | `curl /api/common/config/base` | code 0 | ✓ PASS |
| Admin 登录全链路 | `POST /adminapi/login/signin` | code 0 + token | ✓ PASS |
| 三端页面 | `curl -w %{http_code}` /、/admin/、/mobile/ | 200 200 200 | ✓ PASS |
| 向导自锁 | `curl /api/install/index?step=1` | message 含「已安装」，errcode -1 | ✓ PASS |
| Admin dev server | `curl 5173/` + `/@vite/client` | 200 + 挂载 /src/main.ts + HMR client 200 | ✓ PASS |
| Uniapp H5 | `curl 3000/mobile/` | 200（/ 302 → /mobile） | ✓ PASS |
| CORS 预检 | `OPTIONS /adminapi/login/signin` Origin:5173 | 200 + Allow-Origin:* + 必需头放行 | ✓ PASS |
| 注册验证码通道 | `POST sendMobileCode` + redis-cli KEYS | code 1002 行为验证拦截（既定设计）；accessTimes:mobileCode key 已写入 Redis | ✓ PASS（降级路径与 SUMMARY 一致） |

### Probe Execution

本阶段无 `scripts/*/tests/probe-*.sh` 声明的探针；PLAN 内 `<automated>` 验证命令已在上方 Behavioral Spot-Checks 全部以实测方式重跑通过（非引用 SUMMARY 记录）。

### Requirements Coverage

| Requirement | Source Plan | Description | Status | Evidence |
|-------------|------------|-------------|--------|----------|
| DEV-01 | 01-01 | 一键启动 Nginx+PHP-FPM+MySQL 8.0+Redis 7，通过安装向导环境检测 | ✓ SATISFIED | 五服务 running；6 个硬性扩展在容器内实测存在；安装已完成（检测全绿前置） |
| DEV-02 | 01-01 | PHP 源码 volume 挂载，改码刷新即生效 | ✓ SATISFIED | 行为级探针实测 v1→v2 首请求生效；revalidate_freq=0 容器内确认 |
| DEV-03 | 01-02 | Admin dev server + Vite HMR | ? NEEDS HUMAN | 自动化面全绿（5173/200/main.ts/@vite/client/CORS/env 值）；浏览器 HMR 待人工（人工项 #1） |
| DEV-04 | 01-02 | Uniapp H5 实时编译；小程序微信开发者工具实时预览 | ? NEEDS HUMAN | 自动化面全绿（3000/mobile 200、mp-weixin 产物、env 值）；H5 热更新与微信 GUI 预览待人工（人工项 #2） |
| DEV-05 | 01-01 + 01-02 | 安装向导初始化 + 注册→浏览→下单→后台管理走通 | ? NEEDS HUMAN | 安装段已实测完成（167 表/admin 登录/自锁）；走通段的注册（行为验证码）与下单 UI 闭环待人工（人工项 #3），商品/分类/首页 API 已备妥支撑 |

无 ORPHANED 需求：REQUIREMENTS.md 中 Phase 1 映射的 5 条需求（DEV-01..05）全部被两个 PLAN 的 `requirements` 字段覆盖，无遗漏。

### Prohibitions Compliance（must-NOT 负向检查）

| Prohibition | Status | Evidence |
|-------------|--------|----------|
| 禁止修改 git 跟踪的 Tigshop 源文件 | ✓ 未违反 | `git status --porcelain` 全仓库 tracked 改动恰为基线 2 项（php/vendor/alipaysdk/openapi/v3/ 下两个既有上游 vendor 文件），无新增、未还原 |
| 禁止镜像内 composer install / COPY php 源码 | ✓ 未违反 | Dockerfile 0 处 composer、无 COPY 指令 |
| MySQL/Redis 宿主端口绑 127.0.0.1 | ✓ 未违反 | 实测绑定 127.0.0.1:3307 / 127.0.0.1:6380 |
| php/.env 与 php/install.lock 永不提交 | ✓ 未违反 | 两者均未跟踪（.env 命中 gitignore；install.lock untracked） |
| 禁止 npm install 新包（仅 npm ci） | ✓ 未违反（一致性证据） | 两个 package-lock.json 均无 tracked 改动；node_modules 存在且 dev server 正常运行 |
| 禁止修改 manifest.json 上游 appid | ✓ 未违反 | manifest.json 无改动，appid 仍为上游 demo 值 wxdc90383315466eac |
| 两个 .env.development 永不提交 | ✓ 未违反 | 各自 .gitignore 命中（Admin:21、Uniapp:14） |

### Anti-Patterns Found

| File | Line | Pattern | Severity | Impact |
|------|------|---------|----------|--------|
| （无） | - | 本阶段 5 个新增 Docker 资产 grep 无 TBD/FIXME/XXX/TODO/HACK/PLACEHOLDER | - | 无占位/桩代码；交付物全为功能性配置 |

### Human Verification Required

以下 3 项均为 plan 既定 `<human-check>`（end-of-phase 收集模式），且经本次验证确认为行为依赖型/GUI 绑定，自动化无法替代：

#### 1. Admin 浏览器登录 + HMR 确认（DEV-03）

**Test:** 浏览器打开 http://localhost:5173/，用 admin / admin123456 登录后台；编辑 `view/Tigshop-Admin/src/views/` 下任一页面可见文案并保存，观察浏览器后改回
**Expected:** 登录页样式正常（Element Plus 加载）；登录成功进入后台首页；保存后浏览器无刷新热更新
**Why human:** HMR 是「文件变更→浏览器无刷新更新」的运行时状态转换，@vite/client 200 只证明客户端就绪，不能证明更新真实到达浏览器

#### 2. Uniapp H5 热更新 + 微信开发者工具预览（DEV-04）

**Test:** ① 浏览器打开 http://localhost:3000/mobile，确认首页渲染且 DevTools Network 中 /api/ 请求指向 localhost:8080 且 200；修改 `src/pages/` 任一页面文案观察热更新后改回；② 微信开发者工具导入 `view/Tigshop-Uniapp/dist/dev/mp-weixin`（appid 选「测试号」，项目设置勾选「不校验合法域名」）
**Expected:** H5 渲染正常、热更新生效；微信开发者工具首页渲染且真实请求 localhost:8080/api 成功
**Why human:** H5 渲染质量与微信开发者工具 GUI 预览无法自动化

#### 3. 注册 → 浏览 → 下单 → 后台管理 UAT 闭环（DEV-05 走通部分）

**Test:** ① 后台（http://localhost:5173 或 http://localhost:8080/admin/）admin/admin123456 登录，可直接使用 pure.sql 自带 4 个已上架演示商品（或自建商品上架）；② PC 端 http://localhost:8080 注册新账号（过滑块行为验证；短信验证码从 `docker compose exec redis redis-cli -n 1 KEYS '*mobileCode*'` 找到对应 key 后 GET 取值）；③ 浏览商品详情 → 加入购物车 → 提交订单；④ 后台订单管理确认订单可见且金额/商品正确
**Expected:** 注册成功、订单提交成功（支付通道属 v2，生成待支付订单即达成）、后台可见该订单
**Why human:** 注册行为验证码是真人滑块设计（实测 code 1002 拦截自动化，plan 既定降级路径）；下单闭环为端到端 UI 业务操作

### Gaps Summary

无 gaps。全部 8 条 truths 中 5 条经运行环境实测 VERIFIED（含 DEV-02 行为级探针复验），3 条为 present + wired 但行为需真人确认（DEV-03 HMR、DEV-04 微信预览、DEV-05 UAT 闭环）——全部为 plan 编写时即明确指定的 human-check 项，非执行缺陷。所有 6 项 must-NOT 禁令经核验均未违反，源码冻结保持（全仓库 tracked 改动 = 基线 2 项既有 vendor 修改）。无债务标记、无桩代码、无范围蔓延。

---

_Verified: 2026-09-19T10:24:21Z_
_Verifier: Claude (gsd-verifier)_
