# FastShop — 基于 Tigshop 的自有电商系统

## What This Is

基于开源电商系统 Tigshop（PHP 版，ThinkPHP 8）的自有电商项目。当前阶段只有两件事：**在本地 Mac 的 Docker 中跑起完整开发环境（改代码实时生效），以及用 Docker 把系统部署到云服务器上**。

## Core Value

用 Docker 把 Tigshop 在本地（可开发调试、前后端热更新）和服务器（容器化隔离、可正常使用）都跑起来。源码改动保持最小——小调整随意，大改不做，确保随时能同步上游更新。

## Business Context

- **Customer**: 国内消费者（C 端实物零售），运营方为项目所有者本人
- **Revenue model**: 商品销售收入（上线运营后）
- **Success metric**: 本地开发环境可流畅开发；服务器上商城可正常访问下单
- **Strategy notes**: 先原样跑起来，运营/使用中发现问题再针对性修改

## Requirements

### Validated

Tigshop 开源版开箱即用的能力（2026-09-19 代码库映射确认）：

- ✓ 商品/订单/会员/营销/装修等完整单商户商城功能 — 现有（`php/app/`）
- ✓ 管理后台 SPA — 现有 `view/Tigshop-Admin/`（Vite 可热更新）
- ✓ 移动端商城 Uniapp 源码（H5/小程序实时编译） — 现有 `view/Tigshop-Uniapp/`
- ✓ PC 商城预构建产物 — 现有 `php/public/pc/`
- ✓ 安装向导 — 现有 `php/public/install/`
- ✓ `vendor/` 已随仓库提交 — Docker 构建无需 composer install，直接复制即可

Phase 1 实测验证（2026-09-19，本地 Mac Docker 环境走通）：

- ✓ 本地 Mac Docker 一键启动完整开发环境（Nginx + PHP-FPM + MySQL 8.0 + Redis 7 + 队列五容器，`docker compose up`） — Phase 1（DEV-01）
- ✓ PHP 源码 volume 挂载，本地修改 PHP 刷新即生效（`opcache.revalidate_freq=0`） — Phase 1（DEV-02）
- ✓ Admin 前端 Vite 热更新（:5173）、Uniapp 前端实时编译（H5 :3000 + 微信开发者工具 mp-weixin） — Phase 1（DEV-03, DEV-04）
- ✓ 本地全流程走通（安装向导 → 注册 → 浏览商品 → 下单 → 后台管理） — Phase 1（DEV-05，UAT 3/3 通过）

### Active

v1 目标：本地可开发（✓ 已达成），线上可运行。

- [ ] 服务器全容器化部署（与服务器上其他程序隔离），域名 + HTTPS，可调试 — Phase 2
- [ ] 队列 worker 常驻，超时未支付订单自动取消（可观察状态流转） — Phase 2（DEPLOY-04）
- [ ] `APP_DEBUG=false`、安装向导锁定、Nginx 屏蔽 install 路径 — Phase 2（DEPLOY-06，同时承接 Phase 1 延期项 D-02 pecl redis 锁版 / D-03 nginx 正则锚定 / IN-01..03 生产加固）

### Out of Scope

- **大规模源码重构/功能魔改**（改到与上游面目全非） — 保持与上游 tigshop 的同步能力；**小的配置调整、bug 修复、环境适配性改动是允许的**，节奏为先部署使用、发现问题再针对性改
- vendor/ 移出 git、依赖钉版等仓库卫生 — 用户明确不需要，vendor 入库反而简化 Docker 构建
- 微信支付对接、小程序发布、营销启用、OSS/CDN — 部署之后的运营准备事项，属 v2
- Pro 版功能（多商户/O2O/跨境/批发等） — 本仓库无代码

## Context

- **代码库地图**: `.planning/codebase/`（7 份文档，2026-09-19）
- **官方开发文档离线镜像**: `docs/www.tigshop.com/course/tigshopkf/index.html`（35 篇，含部署 FAQ、前端开发指南）
- **技术栈**: PHP 8.0+ / ThinkPHP 8，Vue3 + Vite + Element Plus（Admin），Uniapp（移动端），MySQL + Redis
- **已有资源**: 国内云服务器（运行着其他程序 → 必须容器化隔离）、已备案域名、微信小程序账号、微信支付商户号
- **上游跟踪**: 本仓库克隆自 tigshop 官方仓库，需保留跟踪上游更新的能力（git diff 最小化）

## Constraints

- **上游可同步性**: 源码改动保持最小 — 小配置/小修复随意，禁止大规模重构，判断标准是是否影响 merge 上游更新（2026-09-19 用户澄清，取代旧"源码冻结"表述）
- **Docker 全覆盖**: 本地与服务器所有组件（含 MySQL/Redis）都运行在 Docker 中 — 服务器还有其他程序，必须环境隔离
- **Tech stack**: PHP 版（ThinkPHP 8）— 不考虑 Java 版
- **Licensing**: Apache-2.0，"Powered by Tigshop" 版权标识保留

## Key Decisions

| Decision | Rationale | Outcome |
|----------|-----------|---------|
| 选用 Tigshop PHP 版做底座 | 100% 开源、功能完整、避免从零开发 | — Pending |
| 不修改源代码，原样部署 | 保持与上游同步能力；使用中发现问题再针对性调整 | ✓ Phase 1 达成——全程零源码改动。**2026-09-19 用户澄清**：非绝对冻结，小配置/小修复允许，仅禁大改 |
| 本地开发环境全 Docker 化 | 环境一致、可复制、不污染 Mac 本机 | ✓ Phase 1 达成 2026-09-19——五容器一键启动，PHP 刷新/Admin HMR/Uniapp 实时编译全通 |
| compose base/override 分层 | base 环境无关供 Phase 2 复用；override 承载本地 bind mount 与端口（MySQL/Redis 绑 127.0.0.1，nginx 8080 全网卡供真机调试） | ✓ Phase 1 达成——base 可直接被 Phase 2 生产编排复用 |
| 官方 php:8.3-fpm 镜像内含 mbstring/curl/opcache | 代码评审曾误判需另行安装，经运行中容器 `php -m` 实测证伪——对容器环境的静态推断须以运行态为准 | ✓ 已证伪并记录于 01-REVIEW.md |
| 服务器全 Docker 化部署 | 服务器运行其他程序，必须隔离；便于迁移重建 | — Pending（Phase 2） |
| 放弃初版 7 阶段规划（含安全加固/仓库卫生） | 与"不改源码"约束冲突，复杂度超出当前需要 | ✓ 已废弃 2026-09-19 |

## Evolution

This document evolves at phase transitions and milestone boundaries.

**After each phase transition** (via `/gsd-transition`):
1. Requirements invalidated? → Move to Out of Scope with reason
2. Requirements validated? → Move to Validated with phase reference
3. New requirements emerged? → Add to Active
4. Decisions to log? → Add to Key Decisions
5. "What This Is" still accurate? → Update if drifted

**After each milestone** (via `/gsd-complete-milestone`):
1. Full review of all sections
2. Core Value check — still the right priority?
3. Audit Out of Scope — reasons still valid?
4. Update Context with current state

---
*Last updated: 2026-09-19 after Phase 1（本地 Mac Docker 开发环境走通，UAT 3/3 通过，12/12 威胁闭环；4 项 Active 需求转入 Validated）*
