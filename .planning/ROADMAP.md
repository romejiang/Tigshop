# Roadmap: FastShop

## Overview

FastShop 基于 Tigshop 开源版（PHP / ThinkPHP 8），v1 只做两件事、不改一行源代码：**Phase 1 在本地 Mac 用 Docker 跑起完整开发环境**（PHP 改码刷新生效、Admin Vite HMR、Uniapp 实时编译），**Phase 2 把系统全容器化部署到云服务器**（Nginx/PHP/MySQL/Redis/队列全进容器、域名+HTTPS、可调试、商城可正常访问下单）。源码冻结是最高约束，所有工作均为环境/配置类。

## Phases

**Phase Numbering:**

- Integer phases (1, 2, 3): Planned milestone work
- Decimal phases (2.1, 2.2): Urgent insertions (marked with INSERTED)

Decimal phases appear between their surrounding integers in numeric order.

- [x] **Phase 1: 本地 Mac Docker 开发环境** - 一键启动完整开发栈，PHP 刷新生效、Admin HMR、Uniapp 实时编译，本地全流程走通 (completed 2026-09-19)
- [ ] **Phase 2: 服务器 Docker 化部署** - 全容器隔离部署，域名 + HTTPS，队列常驻，可调试，商城可正常访问下单

## Phase Details

### Phase 1: 本地 Mac Docker 开发环境

**Goal**: 开发者在 Mac 上一条命令启动完整 Tigshop 开发环境，改代码实时生效，本地全流程可走通
**Mode:** mvp
**Depends on**: Nothing (first phase)
**Requirements**: DEV-01, DEV-02, DEV-03, DEV-04, DEV-05
**Success Criteria** (what must be TRUE):

  1. 一条 `docker compose up` 在 Mac 上启动 Nginx + PHP-FPM + MySQL 8.0 + Redis 7 全套容器，且通过安装向导的环境硬性检测（PHP ≥ 8.0，扩展齐全）
  2. 本地修改任意 PHP 文件后刷新浏览器即生效，无需重建镜像或重启容器
  3. Admin 前端 dev server 运行中，修改 Admin 前端文件后浏览器热更新（Vite HMR）
  4. Uniapp 前端修改后 H5 实时编译热更新；小程序产物可在微信开发者工具中实时预览
  5. 本地环境通过安装向导完成初始化，注册 → 浏览商品 → 下单 → 后台管理全流程可走通

**Plans:** 2/2 plans complete

Plans:
**Wave 1**

- [x] 01-01-PLAN.md — Docker 后端栈（nginx/php-fpm/mysql/redis/queue 五服务）+ 安装向导初始化（DEV-01, DEV-02, DEV-05 安装段）

**Wave 2** *(blocked on Wave 1 completion)*

- [x] 01-02-PLAN.md — Admin/Uniapp 前端 dev 环境（HMR/实时编译/微信预览）+ 注册→下单→后台全流程验收（DEV-03, DEV-04, DEV-05 走通段）

**Research flag**: 规划时对照离线文档镜像 `docs/www.tigshop.com/course/tigshopkf/` 核实安装向导的 PHP 扩展硬性清单，以及 Admin/Uniapp dev server 所需 Node 版本

### Phase 2: 服务器 Docker 化部署

**Goal**: 后端（API+DB+Redis+队列）在云服务器全容器隔离运行，api 子域 HTTPS 可达；Admin/H5 前端静态站部署到阿里云 OSS+CDN；注册下单流程走通（2026-09-19 讨论定稿：前后端分离部署，PC 端不上）
**Mode:** mvp
**Depends on**: Phase 1
**Requirements**: DEPLOY-01, DEPLOY-02, DEPLOY-03, DEPLOY-04, DEPLOY-05, DEPLOY-06
**Success Criteria** (what must be TRUE):

  1. Nginx / PHP / MySQL / Redis / 队列 worker 全部以容器运行，端口、网络、数据卷与服务器上其他程序完全隔离（Caddy 仍占 80/443，fastshop nginx 仅绑 127.0.0.1:8080）
  2. `https://api.shop.everythingisnumber.cn` 经 Caddy 反代可达，证书有效（Caddy 自动签发）；`h5.`/`admin.` 子域经阿里云 CDN + HTTPS 分发
  3. 队列 worker 容器常驻运行，超时未支付订单被自动取消（可观察订单状态流转）
  4. 可查看容器日志、进入容器 shell、连接数据库，线上问题可定位
  5. H5、管理后台均可正常访问，注册 → 浏览 → 下单流程走通；`APP_DEBUG=false`、安装向导已锁定、Nginx 层屏蔽 install 路径（访问返回 404/403）

**Plans**: 1/3 plans executed（2 waves）

Plans:
**Wave 1**

- [x] 02-01-PLAN.md — 生产后端部署资产：compose.prod/prod.conf/zz-prod.ini/Dockerfile 锁版四件套（tracer）+ 服务器链路脚本（push-code/preflight/up/install/verify）（DEPLOY-01, DEPLOY-03, DEPLOY-06）
- [ ] 02-02-PLAN.md — 前端构建与 OSS/CDN 发布流水线：build 双脚本（env 守门断言）+ ossutil64 上传 + CDN 刷新（DEPLOY-05）

**Wave 2** *(blocked on Wave 1 completion)*

- [ ] 02-03-PLAN.md — 分步部署手册（scripts/README.md）+ Caddy 反代片段 + 端到端验收清单（DEPLOY-02, DEPLOY-04, DEPLOY-05）

**Context**: `.planning/phases/02-docker/02-CONTEXT.md`（2026-09-19 discuss-phase 产出，含域名/OSS bucket/CDN 全部决策）
**Research flag**: 微信支付对接为 v2（PAY-01），本阶段不涉及；仅需保证部署架构不阻碍后续支付回调公网可达

## Progress

**Execution Order:**
Phases execute in numeric order: 1 → 2

| Phase | Plans Complete | Status | Completed |
|-------|----------------|--------|-----------|
| 1. 本地 Mac Docker 开发环境 | 2/2 | Complete    | 2026-09-19 |
| 2. 服务器 Docker 化部署 | 1/3 | In Progress|  |
