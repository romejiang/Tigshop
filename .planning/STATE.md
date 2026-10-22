---
gsd_state_version: "1.0"
current_phase: 02
current_phase_name: 服务器 Docker 化部署
status: verifying
stopped_at: Completed 02-03-PLAN.md（Phase 2 全部 3 计划交付，待用户执行部署与验收）
last_updated: "2026-09-22T19:38:06.811Z"
last_activity: 2026-09-21
last_activity_desc: Phase 02 execution started
state_head: e4a91c3e93d948cd973f17a9ce9906deb1d32180
progress:
  total_phases: 2
  completed_phases: 1
  total_plans: 5
  completed_plans: 5
  percent: 50
---

# Project State

## Project Reference

See: .planning/PROJECT.md (updated 2026-09-19 after Phase 1)

**Core value:** 用 Docker 把 Tigshop 在本地（可开发调试、前后端热更新）和服务器（容器化隔离、可正常使用）都跑起来；源码保持最小改动，确保上游可同步。
**Current focus:** Phase 02 — 服务器 Docker 化部署

## Current Position

Phase: 02 (服务器 Docker 化部署) — EXECUTING
Plan: 3 of 3
Status: Phase complete — ready for verification
Last activity: 2026-10-22 - Completed quick task 261022-mdd: PHP 基础镜像固定为 8.3.36，修复 CVE-2026-109618/109619 并完成两台服务器部署验证

Progress: [█████░░░░░] 50%

## Performance Metrics

**Velocity:**

- Total plans completed: 2
- Average duration: -
- Total execution time: 0 hours

**By Phase:**

| Phase | Plans | Total | Avg/Plan |
|-------|-------|-------|----------|
| 01 | 2 | - | - |

**Recent Trend:**

- Last 5 plans: -
- Trend: -

*Updated after each plan completion*
**Per-Plan Metrics:**

| Plan | Duration | Tasks | Files |
|------|----------|-------|-------|
| Phase 01 P01 | 13min | 2 tasks | 8 files |
| Phase 01 P02 | 28min | 3 tasks | 3 files |
| Phase 02 P01 | 17min | 3 tasks | 10 files |
| Phase 02 P02 | 7min | 2 tasks | 4 files |
| Phase 02 P03 | 10min | 2 tasks | 3 files |

## Accumulated Context

### Decisions

Decisions are logged in PROJECT.md Key Decisions table.
Recent decisions affecting current work:

- [约束澄清 2026-09-19]: 用户更正"源码冻结"表述——**不是不能改源码**。小的配置/修复性改动允许，仅禁止大改到与上游面目全非；判断标准=是否影响 merge 上游更新。节奏不变：先部署先用，发现问题再改
- [Scope reset 2026-09-19]: 用户否决初版 7 阶段路线图。核心诉求为保持与上游同步能力（非绝对不改代码）；原规划中的安全加固重构、仓库卫生（vendor/ 出 git、依赖钉版）废弃
- [Scope reset 2026-09-19]: 一切用 Docker — 本地 Mac 开发与服务器部署全容器化（含 MySQL/Redis，服务器还运行其他程序，必须隔离）
- [Scope reset 2026-09-19]: v1 只做两件事：本地 Docker 开发环境（Phase 1）+ 服务器 Docker 化部署（Phase 2）；微信支付/小程序/备份监控等推迟到 v2
- [Deployment]: 部署层允许不改源码的最小防护：`APP_DEBUG=false`、安装向导锁定、Nginx 屏蔽 install 路径（DEPLOY-06）
- [Phase 01]: compose base/override 分层：base 环境无关供 Phase 2 复用，override 承载本地 bind mount 与端口（01-01）
- [Phase 01]: queue 容器接受 .env 生成前 crash-loop、安装后自愈，不加 profiles（01-01 实测首次轮询即 running）
- [Phase 01]: config.json 设 git.allow_default_branch_commits=true：branching_strategy=none 下 sequential 执行直接在 master 提交的 sanctioned 豁免（01-01）
- [Phase 01]: 本仓库 .example.env 的 REDIS 段为无空格格式，向导自身第 521 行修正成功——上游 REDIS HOST bug 在本版本不显现，上游同步后需重评估（01-01）
- [Phase 01]: [Phase 01] Admin .env.development 的 VITE_BASE_DIR 必须留空（同时驱动 vite base 与 vue-router history base）；Uniapp VITE_API_URL 必须显式非空（H5 缺省打 3000 自身、小程序打空串）（01-02）
- [Phase 01]: [Phase 01] pure.sql 实测自带分类树与 4 个已上架演示商品——研究 Pitfall #3『pure 无商品』结论修正，UAT 可直接下单现有商品（01-02）
- [Phase 01]: [Phase 01] ThinkPHP url_route_must 下未知路由渲染 500 而非 404——诊断路由问题时须用对照探针区分『路由不存在』与『控制器异常』（01-02）
- [Phase 02]: [Phase 02] 前端构建守门断言用整行锚定正则（^值[[:space:]]*$）：容忍 CRLF/行尾空白但拒绝篡改值；.env.production 权限保护文件由用户按手册写入，脚本只守不改（02-02） — T-02-10 落地形态：错误 API 地址在构建期被拒绝打包，比子串匹配严格；权限适配决策的执行结论
- [Phase 02]: [Phase 02] 发布脚本零凭证形态：ossutil64 走默认 ~/.ossutilconfig（v1 无 profile 参数）、aliyun 走 --profile everything；参数形态字面量不进注释防验收 grep 误报（02-02） — D-15/D-16 红线执行结论；02-01 --delete 注释同类问题的模式化预防
- [Phase 02]: 手册执行顺序按 must_have 真理钉死：DNS(dig)→Caddy→preflight→push-code→10-up→20-install→30-verify→前端发布；Caddy 前置使证书签发与服务器作业并行 — plan action 章节编号与真理顺序不一致时真理优先；Caddy 章内联 00-preflight 同款路径探测命令解除对 preflight 输出的顺序依赖（02-03）
- [Phase 02]: 02-03 由编排器内联执行：两次 gsd-executor 子代理分派均因路由模型配额（5h/7d 窗 403）失败且零产出，按既定失败恢复路径切换 — 记录流程事实：子代理配额耗尽时编排器内联执行是同等工作目录顺序模式下的合规恢复路径；产物口径与子代理执行一致（02-03）
- [Phase 02]: 手册执行顺序按 CR-01 修复重排：DNS→preflight→push-code→up→install→verify→Caddy（最后）→前端——消灭安装向导公网抢跑窗口；supersede 同日较早的 Caddy 前置决策 — code review CR-01 实证 install.lock 前 /api/install 路由形态对公网无认证可达（nginx ^~ /install 只挡物理路径），重排是唯一彻底手段；用户已在 review 处置决策中批准；P-06（DNS 先于 Caddy）保持（02-03）

### Pending Todos

None yet.

### Blockers/Concerns

- [Phase 1 已解决] ~~核实安装向导 PHP 扩展硬性清单与前端 Node 版本~~ → 安装向导 17 项环境检测全绿，Admin Vite :5173 / Uniapp H5 :3000 / mp-weixin 全部走通（2026-09-19）
- [Phase 2] 微信支付配置属 v2，本里程碑不涉及；部署架构需不阻碍后续支付回调公网可达
- [Phase 2 承接] Phase 1 延期项 D-02（pecl redis 锁版）、D-03（nginx API 正则锚定）、IN-01..03（弱默认口令/docroot PHP 执行/Redis 无认证——仅生产暴露成立）在生产部署层处理，均不触碰源码
- [持续] 代码级隐患（JWT 硬编码、CORS `*`、默认凭据）按"先用后改"策略暂缓，已记录在 `.planning/codebase/CONCERNS.md` 备查——约束已澄清为最小改动而非冻结，需要时可直接小改

### Quick Tasks Completed

| # | Description | Date | Commit | Status | Directory |
|---|-------------|------|--------|-----------|---|
| 260921-1bv | 服务器零编译部署：PHP 成品镜像 Mac 交叉构建 + SSH 流传输，compose 从 build 改为引用预构建镜像 | 2026-09-21 | 910a8f1b | — | [260921-1bv-php-mac-ssh-compose-build](./quick/260921-1bv-php-mac-ssh-compose-build/) |
| 2 | 20-install 前置检查误纳 queue 致全新安装卡死：必检改四容器 + 收口 restart queue 自愈（UAT 实机发现） | 2026-09-20 | 7fd6457d | — | — |
| 3 | 20-install step2 门禁放行 swoole 提示项（UAT 实机发现） | 2026-09-20 | ac5492ad | — | — |
| 4 | 30-verify 向导重访探针改 ASCII 判据（json_encode 中文转义，UAT 实机发现） | 2026-09-20 | b9b0aa87 | — | — |
| 5 | oss-upload 凭证改项目内 .env.oss（跨账号 403，UAT 实机发现） | 2026-09-20 | 3876f65a | — | — |
| 6 | pipefail/SIGPIPE 竞态清除（cdn-refresh 命中后全脚本 sweep，UAT 实机发现） | 2026-09-20 | 09d29b86 | — | — |
| 7 | oss-upload 淘汰 ossutil64 统一走 aliyun CLI（用户决策） | 2026-09-20 | c436f0e4 | — | — |
| 8 | deploy-admin/deploy-h5 一键发布脚本（一端一条命令，用户决策） | 2026-09-20 | a7cb3a9a | — | — |
| 9 | H5 构建 base /mobile→根（拆分部署资源前缀修复，UAT 实机发现） | 2026-09-20 | baf71c9d | — | — |
| 10 | CORS 预检白名单补齐 X-CSRF-Token（登录跨域拦截，UAT 实机发现） | 2026-09-20 | 9bde503d | — | — |
| 11 | deploy-server.sh 服务器端一键更新（rsync+重启 php/queue，用户需求） | 2026-09-20 | c78c803a | — | — |
| 12 | .env.local 便捷变量机制（三脚本自动加载，免 export，用户需求） | 2026-09-20 | c027b1d6 | — | — |
| 13 | deploy-server 远端重启补 source .env.deploy（UAT 实机发现） | 2026-09-20 | eeb6d79a | — | — |
| 260923-4p7 | 本地开发环境 Docker 启停单一入口 scripts/dev.sh（up/down/status/透传；本地双 -f 钉死，与 server/cf.sh 对称） | 2026-09-23 | e4a91c3e | — | [260923-4p7-scripts-docker-docker-compose-f-docker-c](./quick/260923-4p7-scripts-docker-docker-compose-f-docker-c/) |
| 260925-2ut | 微信小程序服务器域名校验文件上门：docroot 落位 + nginx 精确放行 + 部署手册新节（服务器侧动作待用户执行） | 2026-09-25 | 294c267d | — | [260925-2ut-docs-ko6tdlzsw6-txt-493032f4dbc5f28d1cd0](./quick/260925-2ut-docs-ko6tdlzsw6-txt-493032f4dbc5f28d1cd0/) |
| 260925-4g7 | 小程序上传硬墙消除：非法路径 stepTow..vue→stepTwo.vue + manifest 内置正式 AppID + 新增 build-mp-weixin.sh（守门/清空/五道门，主包 9.28MB→1.39MB） | 2026-09-25 | 10d13995 | — | [260925-4g7-git-mv-view-tigshop-uniapp-src-pages-res](./quick/260925-4g7-git-mv-view-tigshop-uniapp-src-pages-res/) |
| 261010-pd9 | 忘记密码短信验码恒失败：checkMobile 的 event 写死 forget_password 与前端 forgetPassword 不一致致缓存 key 错位，1 行对齐（线上 nginx 日志实证；邮箱链路经核实无此问题） | 2026-10-10 | d7334a54 | — | [261010-pd9-login-php-checkmobile-event-forget-passw](./quick/261010-pd9-login-php-checkmobile-event-forget-passw/) |
| 261012-mn2 | 第二个商城实例 anything 的独立部署套件：scripts/anything/ 21 文件（16 脚本 + nginx 模板 + Caddy 片段 + 配置契约 + 手册），零硬编码、-p anything 钉死 project 名、前端走 Vite .env.production.local 覆盖，fastshop 现有资产逐字节零改动（服务器首跑待用户执行） | 2026-10-12 | ee011193 | Needs Review | [261012-mn2-anything-scripts-anything-fastshop](./quick/261012-mn2-anything-scripts-anything-fastshop/) |
| 261018-wzv | 在 AGENTS.md 记录阿里云 CDN 创建与优化 Runbook：DNS 归属验证、CNAME、参考配置白名单、私有 OSS 回源、目标回读与 HTTPS 证书例外 | 2026-10-18 | 041fae1b | — | [261018-wzv-agents-md-cdn-everything-profile-dns-add](./quick/261018-wzv-agents-md-cdn-everything-profile-dns-add/) |
| 261022-mdd | PHP 安全升级：基础镜像固定 `php:8.3.36-fpm`，重建 fastshop/anything 的 php+queue 并验证 API；修复 CVE-2026-109618、CVE-2026-109619 | 2026-10-22 | 28e11e85 | — | [261022-mdd-php-docker-php-dockerfile-from-php-8-3-f](./quick/261022-mdd-php-docker-php-dockerfile-from-php-8-3-f/) |

## Deferred Items

Items acknowledged and deferred at milestone close, most recent first:

| Category | Item | Status | Deferred At | Milestone |
|----------|------|--------|-------------|-----------|
| *(none)* | | | | |

## Session Continuity

Last session: 2026-09-20T11:44:15.266Z
Stopped at: Completed 02-03-PLAN.md（Phase 2 全部 3 计划交付，待用户执行部署与验收）
Resume file: None
