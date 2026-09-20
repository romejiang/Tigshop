---
phase: 02-docker
verified: 2026-09-20T14:05:00Z
status: human_needed
score: 2/5 must-haves verified
covered_files: [.planning/REQUIREMENTS.md, .planning/ROADMAP.md, .planning/phases/02-docker/02-01-PLAN.md, .planning/phases/02-docker/02-01-SUMMARY.md, .planning/phases/02-docker/02-02-PLAN.md, .planning/phases/02-docker/02-02-SUMMARY.md, .planning/phases/02-docker/02-03-PLAN.md, .planning/phases/02-docker/02-03-SUMMARY.md, .planning/phases/02-docker/02-CONTEXT.md, .planning/phases/02-docker/02-REVIEW.md, docker-compose.prod.yml, docker/nginx/prod.conf, docker/php/Dockerfile, docker/php/zz-prod.ini, scripts/README.md, scripts/acceptance-checklist.md, scripts/build-admin.sh, scripts/build-h5.sh, scripts/cdn-refresh.sh, scripts/lib/preflight.sh, scripts/oss-upload.sh, scripts/push-code.sh, scripts/server/00-preflight.sh, scripts/server/10-up.sh, scripts/server/20-install.sh, scripts/server/30-verify.sh, scripts/server/caddy-api-snippet.conf]
covered_digest: "v1:sha256:c41cb811e487ab9612aab6262fb2874703ebb1f3822a67ab327d49c2bbf31fec"
behavior_unverified: 3
overrides_applied: 1
overrides:
  - must_have: "手册钉死执行顺序：DNS 生效（dig 验证）→ Caddyfile 追加并 reload → 00-preflight → push-code → 10-up → 20-install → 30-verify → 前端构建/上传/CDN 刷新（P-06 顺序约束）"
    reason: "CR-01 安全重排：原顺序在「起栈完成→安装完成」窗口内把无认证的 /api/install/index?step=3 暴露到公网（域名随 CT 日志可被发现）。用户批准的新顺序 DNS→preflight→push-code→up→install→verify→Caddy(第8章，最后)→前端 已在 scripts/README.md 落地（章序实测确认），P-06 子约束（DNS 先于 Caddy）保持。记录于 02-REVIEW.md 处置表与 02-03-SUMMARY.md Deviations。"
    accepted_by: "romejiang（用户，2026-09-20 会话内批准「全修（含 CR-01 重排）」）"
    accepted_at: "2026-09-20T21:24:29+08:00"
behavior_unverified_items:
  - truth: "SC2：api 子域经 Caddy 反代 HTTPS 可达且证书有效；h5./admin. 子域经阿里云 CDN + HTTPS 分发"
    test: "按 README 第 2/8/9 章完成 DNS、Caddy 追加 reload、前端发布后：curl -sI https://api.shop.everythingisnumber.cn/api/common/config/base 返回 200 且 curl -vI 可见有效证书链；无痕窗口访问 https://h5.shop.everythingisnumber.cn/ 与 https://admin.shop.everythingisnumber.cn/ 均 200"
    expected: "api 200 + 有效证书链（Caddy 自动签发）；双前端域名 200；深链 /pages/index/index 返回 200 而非 404 状态码"
    why_human: "D-00：Claude 不直连生产；DNS 传播、Caddy 证书签发、CDN 域名与证书挂载均为用户侧/云侧实时操作，静态检查无法触达"
  - truth: "SC3：队列 worker 容器常驻运行，超时未支付订单被自动取消（可观察订单状态流转）"
    test: "acceptance-checklist.md 第五组：Admin 后台把「超时未支付自动取消」设为 1 分钟 → H5 下单不支付 → $CF logs -f queue 观察 OrderCancelJob 消费 → 订单状态流转为已取消"
    expected: "1 分钟内 queue 日志出现 OrderCancelJob 消费记录，订单状态变为已取消"
    why_human: "状态流转是运行时行为：queue:listen + restart 常驻为静态已证，但真实消费链路需活体部署才能观察，无测试可替代"
  - truth: "SC5：H5、管理后台均可正常访问，注册 → 浏览 → 下单流程走通"
    test: "acceptance-checklist.md 第四组：H5 注册新账号 → 浏览 pure.sql 自带演示商品 → 下单（支付跳过，v2 PAY-01）→ Admin 后台登录可见该订单"
    expected: "注册成功、商品列表/详情可见、下单成功、Admin 订单列表可见该订单"
    why_human: "端到端业务链路跨 CDN 前端 + 公网 API + 数据库，只能在真实部署完成后由用户走一遍"
human_verification:
  - test: "按 scripts/README.md 第 0-9 章完整执行部署（控制台准备→DNS→preflight→push-code→起栈→安装→验证→Caddy→前端发布）"
    expected: "每章「预期输出」与实际一致；10-up/20-install/30-verify 退出码均为 0，30-verify 七项全 PASS"
    why_human: "D-00 交付模型：全部服务器/云端操作由用户手工执行，Claude 不直连生产；手册可执行性只能由照做一遍验证"
  - test: "scripts/acceptance-checklist.md 五组 25 条逐条勾选"
    expected: "全部打勾：服务器侧（30-verify 全 PASS + HTTPS 200 + 证书链）、前端侧（双域名 200 + 深链 200 + 无 CORS 报错）、CORS 实测（双源精确回显单 ACAO + 非法源无 ACAO）、业务链路（注册→下单→后台见单）、队列与防护（OrderCancelJob 1 分钟观察 + install 404 + 已安装守卫 + 无堆栈 + 可调试四命令）"
    why_human: "清单即 UAT 载体，覆盖 DEPLOY-02..06 的全部运行时验收面"
  - test: "部署与验收全部通过后执行 README 第 13 章：阿里云控制台轮换曾明文出现的 AccessKey，更新 ~/.ossutilconfig 与 aliyun --profile everything 凭证"
    expected: "轮换后重跑 oss-upload.sh 与 cdn-refresh.sh 前置检查仍通过"
    why_human: "凭证轮换是控制台手工操作，且只有用户知道明文暴露过的那把 Key"
---

# Phase 02: 服务器 Docker 化部署 Verification Report

**Phase Goal:** 后端（API+DB+Redis+队列）在云服务器全容器隔离运行，api 子域 HTTPS 可达；Admin/H5 前端静态站部署到阿里云 OSS+CDN；注册下单流程走通（前后端分离部署，PC 端不上）
**Verified:** 2026-09-20T14:05:00Z
**Status:** human_needed
**Re-verification:** No — initial verification

**交付模型前置说明（D-00）：** 本阶段交付物为部署**资产**（17 个仓库内文件：4 配置 + 10 脚本 + 手册/Caddy 片段/验收清单），由用户手工执行上线；按设计此刻不存在活体部署。验证标准为资产的完整性、正确性、内部一致性、需求全覆盖——活体系统存在性不属于本阶段可验证范围，统一路由至人工验证段。

## Goal Achievement

### Observable Truths（ROADMAP Success Criteria 契约层）

| #   | Truth   | Status     | Evidence       |
| --- | ------- | ---------- | -------------- |
| 1 | SC1：五组件全容器运行，端口/网络/数据卷与其他程序完全隔离（nginx 仅 127.0.0.1:8080） | ✓ VERIFIED | `docker compose -f base -f prod config` 实测：CONFIG-OK + ISOLATION-OK（mysql/redis 零 ports 键、nginx 唯一端口 host_ip=127.0.0.1）；`name: fastshop` 独立 project；prod.yml 五服务 restart: unless-stopped；queue = `think queue:listen`；base 三文件经 git log 证实 Phase 2 零改动 |
| 2 | SC2：api 子域 HTTPS 可达（Caddy 签发）；h5./admin. 经 CDN+HTTPS 分发 | ⚠️ PRESENT_BEHAVIOR_UNVERIFIED | 资产齐：caddy-api-snippet.conf（reverse_proxy 127.0.0.1:8080 + reload 两分支 + DNS 前置）、README 第 2/8 章、清单 HTTPS/证书探针；活体可达性与证书签发只能用户实测 |
| 3 | SC3：队列 worker 常驻，超时未支付订单自动取消（状态流转可观察） | ⚠️ PRESENT_BEHAVIOR_UNVERIFIED | 静态行齐：base queue:listen + restart、30-verify 探针⑦、清单 1 分钟观察法；消费行为无测试可代验 |
| 4 | SC4：可查日志、进 shell、连数据库，问题可定位 | ✓ VERIFIED | README 第 10 章五类入口命令与 compose 服务名逐一对账一致（ps/logs/exec php/exec mysql/exec redis-cli + restart php queue）；清单第五组可调试四条逐字一致 |
| 5 | SC5：H5/Admin 可访问，注册→浏览→下单走通；DEBUG=false、向导锁定、install 路径 404 | ⚠️ PRESENT_BEHAVIOR_UNVERIFIED | 防护半句已静态证实（20-install.sh 收口 DEBUG=false 断言 + install.lock 补锁 + prod.conf `^~ /install` 404 + zz-prod.ini display_errors Off）；业务链路半句需活体 E2E |

**Score:** 2/5 truths verified（3 条 present + wired，行为待用户部署后实测）

### Plan 级 must_haves 覆盖（24 条真理）

| Plan | 真理数 | 结果 |
|------|--------|------|
| 02-01（后端部署资产） | 10 | 10 ✓（双 -f 钉死/零宿主端口/必需变量拒绝/PHP 收口/CORS 屏蔽+白名单/install 404/redis-6.3.0 锁版/向导三步驱动+收口断言/www-data 权限链/七项探针——全部文件内实证 + 行为抽测定量通过） |
| 02-02（前端发布流水线） | 6 | 6 ✓（双守门断言/产物落点/ossutil64 cp -r -u -f 双 bucket 零凭证/RefreshObjectCaches 双域名 Directory 级/幂等性） |
| 02-03（手册+Caddy+清单） | 8 | 7 ✓ + 1 PASSED (override)（执行顺序真理按 CR-01 用户批准重排验收，见 frontmatter overrides） |

### Required Artifacts

| Artifact | Expected    | Status | Details |
| -------- | ----------- | ------ | ------- |
| `docker-compose.prod.yml` | 生产增量：必需变量/requirepass/回环 8080/挂载/restart | ✓ VERIFIED | 42 行；`--requirepass`、三处 `:?必须设置`、`127.0.0.1:${HTTP_PORT:-8080}:80`、zz-prod.ini 挂载、name: fastshop 均在位；mysql/redis 无 ports |
| `docker/nginx/prod.conf` | API-only vhost：CORS 白名单/install 404/PHP 收口 | ✓ VERIFIED | 70 行；fastcgi_hide_header ×5（grep -F 实测）、`location = /index.php`、`location ^~ /install`（20 行）、锚定 API 正则、双源 map 白名单；官方 nginx:1.27-alpine 镜像 `nginx -t` 通过 |
| `docker/php/zz-prod.ini` | 生产 PHP 参数 | ✓ VERIFIED | 12 行；`opcache.validate_timestamps = 0`、expose_php Off、display_errors Off 等九条 |
| `docker/php/Dockerfile` | pecl redis 锁版 | ✓ VERIFIED | `pecl install redis-6.3.0`（12 行）；FROM php:8.3-fpm 未动；头注释已更正为本地/生产共用（IN-05）；02-01 执行窗内构建的 fastshop-php:prod-test 镜像实测 phpversion("redis")=6.3.0 |
| `scripts/lib/preflight.sh` | 公共前置检查函数库 | ✓ VERIFIED | require_var/require_cmd/confirm_danger + CF 双文件前缀；零顶层副作用 |
| `scripts/push-code.sh` | rsync 直传（排除运行态） | ✓ VERIFIED | SERVER_HOST/DEPLOY_USER `:?` 必需；排除清单含 install.lock/public/storage/runtime/.env*；--dry-run 透传；无删除式同步参数 |
| `scripts/server/00-preflight.sh` | 服务器环境探测 | ✓ VERIFIED | FAIL 六项（docker≥20/compose v2/磁盘≥10G/${HTTP_PORT:-8080} 参数化（IN-03)/rsync/Caddy 双分支）+ WARN 三项 + 残留检测；纯只读 |
| `scripts/server/10-up.sh` | 起栈（双 -f + 预检 + 权限） | ✓ VERIFIED | export DEPLOY_ROOT 兜底（WR-04）；P-01 预检收紧模式（IN-06）；mysql healthy 轮询 90s；mkdir + chown -R 33:33 双目录 |
| `scripts/server/20-install.sh` | 向导驱动 + 锁定校验 | ✓ VERIFIED | step1→2→3、dbname 恒 tigshop、redispwd=REDIS_PASSWORD、幂等跳过、`--user www-data` 自检 ×3、收口五步（收回属主 id -un/id -gn（WR-07）→补锁→tr '\r' '\n' 归一化断言 ×2（CR-02）→chmod 600（WR-09））；口令字符守门（WR-01）+ mktemp 600 -d@（WR-02） |
| `scripts/server/30-verify.sh` | 七项只读探针 | ✓ VERIFIED | 五容器/API code:0/已安装/install 404/redis 认证 PONG/mysql 表计数 >100（\|\| true 兜底，WR-05）/queue 日志+观察法指引；末行指引对齐新章序（WR-08） |
| `scripts/build-admin.sh` | Admin 构建（守门先行） | ✓ VERIFIED | 整行锚定守门 ×2 → npm ci → npm run build → 产物非空 + js 域名注入抽查 |
| `scripts/build-h5.sh` | H5 构建（守门先行） | ✓ VERIFIED | 同构 + js 域名注入抽查（IN-01 已补，与 Admin 对称） |
| `scripts/oss-upload.sh` | 双 bucket 增量同步 | ✓ VERIFIED | 前置三检（含 index.html 非空）+ cp -r -u -f ×2 + ls 抽查；零凭证参数、无 profile 形态（v1 语法） |
| `scripts/cdn-refresh.sh` | 双域名目录级刷新 | ✓ VERIFIED | aliyun + profile everything 前置探测；RefreshObjectCaches --region cn-beijing --ObjectType Directory ×2；RefreshTaskId 透传 |
| `scripts/README.md` | 分步部署手册 | ✓ VERIFIED | 406 行 14 章；九脚本全引用、六关键串全覆盖；CR-01 新章序实测：2 DNS→3 preflight→4 push-code→5 起栈→6 安装→7 验证→8 Caddy（最后）→9 前端；P-09 四项/P-05 证书季度续期/IN-07 口令首初始化/第 13 章 AccessKey 轮换均在位 |
| `scripts/server/caddy-api-snippet.conf` | Caddy 反代片段 | ✓ VERIFIED | `api.shop.everythingisnumber.cn { reverse_proxy 127.0.0.1:8080 }` + validate/reload 两分支 + DNS 前置 + 只追加警告 |
| `scripts/acceptance-checklist.md` | 端到端验收清单 | ✓ VERIFIED | 五组 25 条勾选；OrderCancelJob 观察法、install 404/已安装双探针、CORS 双源+非法源、可调试四命令齐备 |

### Key Link Verification

| From | To  | Via | Status | Details |
| ---- | --- | --- | ------ | ------- |
| prod.conf | php 容器 | `fastcgi_pass php:9000` | ✓ WIRED | 52 行在位；compose 服务名解析经 merge 实测（CONFIG-OK） |
| prod.yml redis command | 20-install.sh redispwd | 同一 REDIS_PASSWORD | ✓ WIRED | 两侧均引用同一必需变量；30-verify 探针⑤以同变量认证得 PONG 的闭环设计 |
| 10-up.sh | docker-compose.prod.yml | 显式双 -f | ✓ WIRED | CF 封装 `up -d --build`；四服务器脚本零裸 `docker compose` 行（grep 实测） |
| push-code.sh | 服务器 DEPLOY_ROOT | rsync 排除清单 | ✓ WIRED | `--exclude='/php/runtime/'` 等十项排除逐条在位 |
| build-admin.sh / build-h5.sh | .env.production | 守门 grep 锚定断言 | ✓ WIRED | 整行锚定正则（容忍 CRLF），缺失/错值即非零退出 |
| oss-upload.sh | OSS bucket | `ossutil64 cp` | ✓ WIRED | 双 bucket 名与 D-08/D-09 逐字一致 |
| cdn-refresh.sh | 阿里云 CDN | `--profile everything` | ✓ WIRED | profile/region/ObjectType 与 D-16 逐字一致 |
| README.md | scripts/ 九脚本 | 逐章引用 | ✓ WIRED | 九个脚本名全部 grep 命中，无缺引 |
| README DNS 章 | caddy-api-snippet.conf | dig 前置 → 追加 reload | ✓ WIRED | 第 2 章 dig 验证 + 第 8 章前置双条件 |
| acceptance-checklist.md | 30-verify.sh | 口径承接 | ✓ WIRED | 清单第一组七项与脚本探针逐字一致 |

### Data-Flow Trace (Level 4)

本阶段无动态渲染物；等价数据流 = 配置→容器→网关→PHP 与脚本→云 CLI：

| Artifact | Data Variable | Source | Produces Real Data | Status |
| -------- | ------------- | ------ | ------------------ | ------ |
| prod.yml 插值 | DB_ROOT_PASSWORD/DB_PASSWORD/REDIS_PASSWORD/DEPLOY_ROOT/HTTP_PORT | 用户 .env.deploy（README 第 5 章模板，chmod 600，永不入 git） | 是（merge 实测 testroot/testdb/testredis 正确注入） | ✓ FLOWING |
| 20-install.sh step3 | dbpwd/redispwd/account/password | 同上环境变量 → mktemp 600 JSON | 是（无静态回退） | ✓ FLOWING |
| build 双脚本 | API 域名 | 用户手改的 .env.production（守门整行锚定） | 是（产物 js 注入抽查兜底） | ✓ FLOWING |
| oss-upload / cdn-refresh | 凭证 | ~/.ossutilconfig / aliyun profile everything | 是（命令行零凭证） | ✓ FLOWING |

### Behavioral Spot-Checks

| Behavior | Command | Result | Status |
| -------- | ------- | ------ | ------ |
| 10 脚本 bash 语法 | `bash -n` ×10 | 全过 | ✓ PASS |
| 双文件 config 插值 | `docker compose -f base -f prod config --quiet`（注入测试变量） | CONFIG-OK | ✓ PASS |
| 隔离断言 | config --format json + python3 断言 | ISOLATION-OK（mysql/redis 零 ports、nginx 唯一 127.0.0.1） | ✓ PASS |
| 必需变量拒绝 | `env -u` 三变量后 config | 非零退出（REDIS_PASSWORD 缺失即拒） | ✓ PASS |
| nginx 配置语法 | 官方 nginx:1.27-alpine `nginx -t` 挂载 prod.conf | syntax is ok / test is successful | ✓ PASS |
| D-02 锁版实证 | `docker run fastshop-php:prod-test php -r 'echo phpversion("redis");'`（镜像构建于 02-01 执行窗 18:22Z） | 精确输出 `6.3.0` | ✓ PASS |
| WR-06 误报独立复核 | `docker run fastshop-php:prod-test php -m` | `Zend OPcache` 已加载——评审「误报排除」裁决成立 | ✓ PASS |
| 合并语义 | config json 断言 mysql 环境覆盖+继承、redis requirepass、queue listen+restart | MERGE-OK | ✓ PASS |
| 密钥扫描 | LTAI/弱口令/--access-key-* 模式 grep 全部 17 文件 | 零命中 NO-SECRET-OK | ✓ PASS |
| CF 钉死 | 四服务器脚本裸 `docker compose` grep | 零命中；CF 定义在 lib | ✓ PASS |
| 手册完整性 | 九脚本引用/六关键串/章节数 | 全命中；14 章 ≥10 | ✓ PASS |
| 清单结构 | 勾选数与关键串 | 25 ≥15；OrderCancelJob/OPTIONS/nonexistent 全在 | ✓ PASS |
| base 零污染 | git log docker-compose.yml/override/default.conf/zz-dev.ini | 最近提交均为 Phase 1 的 8655a54f | ✓ PASS |

### Probe Execution

SKIPPED——本阶段 PLAN/SUMMARY 未声明任何 probe，仓库内亦无 `scripts/**/probe-*.sh`（find 实测为空）。02-01 计划自带的六条 automated 验证已在本报告 Spot-Checks 段以同等命令独立重跑通过。

### Requirements Coverage

| Requirement | Source Plan | Description | Status | Evidence |
| ----------- | ---------- | ----------- | ------ | -------- |
| DEPLOY-01 | 02-01 | 五组件容器化、与其他程序完全隔离 | ✓ SATISFIED（资产层） | name:fastshop 独立 project；ISOLATION-OK 实测；restart 策略五项；活体运行→人工验证 1 |
| DEPLOY-02 | 02-03 | 已备案域名绑定，HTTPS 证书生效 | ✓ SATISFIED（资产层） | caddy 片段 + README 第 1.3/2/8 章（DNS/CDN 证书/Caddy 签发）+ 清单 HTTPS/证书探针；活体签发→人工验证 1/2 |
| DEPLOY-03 | 02-01, 02-03 | 队列常驻，超时订单正常消费 | ✓ SATISFIED（资产层） | queue:listen + restart unless-stopped（base+merge 实测）；清单 OrderCancelJob 1 分钟观察法；消费行为→人工验证 2 |
| DEPLOY-04 | 02-03 | 可调试：日志/shell/数据库可访问 | ✓ SATISFIED | README 第 10 章五类入口与 compose 服务名对账一致；清单可调试四条 |
| DEPLOY-05 | 02-02, 02-03 | H5/Admin 可访问，注册→下单走通（PC 不上） | ✓ SATISFIED（资产层） | 构建/上传/刷新四脚本全链路 + 清单业务链路组；活体 E2E→人工验证 2 |
| DEPLOY-06 | 02-01 | 最小防护：DEBUG=false、向导锁定、install 屏蔽 | ✓ SATISFIED | 20-install.sh 收口 DEBUG=false 断言 + install.lock 双保险 + prod.conf `^~ /install` 404 + 30-verify 探针③④ |

六个需求 ID 全部被 plan frontmatter 声明且均有资产证据；REQUIREMENTS.md 追踪表 Phase 2 ↔ DEPLOY-01..06 一一对应，无孤儿需求。

### Anti-Patterns Found

| File | Line | Pattern | Severity | Impact |
| ---- | ---- | ------- | -------- | ------ |
| scripts/server/20-install.sh | 70 | `XXXXXX`（mktemp 模板必需字符） | ℹ️ Info（误报排除） | 非债务标记，mktemp 语法要求 |
| scripts/server/30-verify.sh | 87 | 末行手册章节引用「Caddy 追加 api 反代段（公网上线）」与 README 第 8 章题「…（服务器，公网上线）」差「服务器，」三字 | ℹ️ Info | 指引无歧义，不影响定位 |
| docker-compose.prod.yml | 14/20/26 | `${DEPLOY_ROOT}` 未加 `:?`（WR-04 建议的前半段未采纳，实际修复走三脚本 export 兜底路径） | ℹ️ Info | D-00 下一切 compose 调用经脚本/手册约束（先 source .env.deploy），残余暴露面仅限用户绕过手册裸跑 CF 且未注入变量——compose 会打 warning；可后续加 `:?` 收口 |

### Code Review 修复实证对账（02-REVIEW.md 18 条）

- **CR-01 ✓**：README 章序实测 6 安装→7 验证→8 Caddy（最后），第 0 章含完整安全理由；本报告以 override 形式正式记录
- **CR-02 ✓**：20-install.sh 104/107 行 `tr '\r' '\n'` 归一化后再 grep 断言
- **WR-01 ✓**（口令字符守门 63-68 行）、**WR-02 ✓**（mktemp 600 + `-d @file`，70/89 行）、**WR-03 ✓**（README 第 5 章 ADMIN_PASS 入 .env.deploy，非命令行内联）、**WR-04 ✓**（10/20/30 三脚本均 `export DEPLOY_ROOT` 兜底）、**WR-05 ✓**（30-verify 69 行 `\|\| true`）、**WR-07 ✓**（97 行 `id -un`/`id -gn`）、**WR-08 ✓**（末行指向 Caddy 章，与新章序一致）、**WR-09 ✓**（110 行 `chmod 600 php/.env`）
- **WR-06 误报排除 ✓ 独立复核成立**：prod-test 镜像 `php -m` 实测 `Zend OPcache` 已加载
- **IN-01 ✓**（build-h5.sh 42-45 行 js 注入抽查）、**IN-03 ✓**（00-preflight 45 行 HTTP_PORT 参数化）、**IN-05 ✓**（Dockerfile 头注释已更正）、**IN-06 ✓**（10-up.sh 26 行映射形态收紧）、**IN-07 ✓**（README 第 5 章 + 第 12 章故障表）；**IN-02/IN-04 维持现状**（复核不成立/有意保留，处置表理由成立）

### Human Verification Required

#### 1. 全手册端到端执行（DEPLOY-01..06 活体总验收）

**Test:** 按 `scripts/README.md` 第 0-9 章照做：控制台准备（OSS 四项/CDN 双域名+证书/凭证自查）→ DNS → 00-preflight → push-code（先 --dry-run 核对排除清单）→ .env.deploy + 10-up → 20-install → 30-verify → Caddy 追加 reload → build-admin → build-h5 → oss-upload → cdn-refresh
**Expected:** 每章预期输出与实际一致；10-up/20-install/30-verify 退出码 0；30-verify 七项全 PASS
**Why human:** D-00——Claude 不直连生产，手册可执行性只能由用户照做一遍验证（SC1 活体半、SC2/3/5 全部在此收割）

#### 2. acceptance-checklist.md 五组 25 条逐条勾选

**Test:** 部署完成后按清单执行：服务器侧 3 条（30-verify 全 PASS、api HTTPS 200、证书链）→ 前端侧 4 条（双域名 200、深链 200、无 CORS 报错）→ CORS 实测 3 条（双源精确回显单 ACAO、非法源无 ACAO）→ 业务链路 4 条（注册→浏览→下单→后台见单）→ 队列与防护+可调试 11 条（OrderCancelJob 1 分钟观察、install 404、已安装守卫、无堆栈、可调试四命令）
**Expected:** 25 条全部打勾
**Why human:** 清单即 UAT 载体；覆盖 SC2/SC3/SC5 三条 behavior-unverified 真理的全部运行时判据

#### 3. 收尾 AccessKey 轮换（安全收口）

**Test:** 验收全过后执行 README 第 13 章：阿里云控制台轮换曾明文出现的 AccessKey，更新 `~/.ossutilconfig` 与 `aliyun --profile everything`，重跑两脚本前置检查
**Expected:** 轮换后 oss-upload.sh 与 cdn-refresh.sh 前置检查仍通过
**Why human:** 控制台手工操作；只有用户持有那把曾明文暴露的 Key

### Gaps Summary

无差距（gaps: 空）。全部 17 个交付文件存在、实质、接线正确；三 plan 共 24 条 plan 级真理 23 条直接验证通过、1 条（手册执行顺序）按用户批准的 CR-01 重排以 override 形式通过；ROADMAP 五条 Success Criteria 中 2 条纯静态全证、3 条资产层全备但行为断言依赖活体部署——按 D-00 交付模型这是设计使然而非缺陷，全部路由至人工验证段。评审 18 条发现全部对账闭合（含独立复跑的 WR-06 误报复核）。三条 ℹ️ Info 级观察不阻塞推进。

---

_Verified: 2026-09-20T14:05:00Z_
_Verifier: Claude (gsd-verifier)_
