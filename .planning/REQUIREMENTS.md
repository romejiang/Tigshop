# Requirements: FastShop（基于 Tigshop 的自有电商系统）

**Defined:** 2026-09-19
**Core Value:** 不改一行源代码，用 Docker 把 Tigshop 在本地（可开发调试、前后端热更新）和服务器（容器化隔离、可正常使用）都跑起来。

## v1 Requirements

v1 = 本地开发环境 + 服务器部署。全部为环境/配置类工作，**不修改任何 Tigshop 源代码**。

### 本地开发环境 (DEV)

- [x] **DEV-01**: Mac 本地用 docker-compose 一键启动完整环境（Nginx + PHP-FPM + MySQL + Redis 容器），版本满足 Tigshop 安装要求（PHP ≥ 8.0，建议 8.3；MySQL 8.0；Redis 7）
- [x] **DEV-02**: PHP 源码以 volume 挂载进容器，本地修改 PHP 文件后刷新页面即生效（无需重建镜像）
- [x] **DEV-03**: Admin 前端开发模式运行（Vite dev server），修改 Vue/TS 文件浏览器热更新（HMR）
- [x] **DEV-04**: Uniapp 前端开发模式运行，H5 实时编译热更新；小程序可通过微信开发者工具实时预览
- [x] **DEV-05**: 本地环境通过安装向导完成初始化，注册 → 浏览 → 下单 → 后台管理全流程可走通

### 服务器部署 (DEPLOY)

- [x] **DEPLOY-01**: 服务器上全部组件容器化运行（Nginx / PHP / MySQL / Redis / 队列 worker），与服务器上其他程序完全隔离
- [x] **DEPLOY-02**: 已备案域名绑定，HTTPS 证书生效
- [x] **DEPLOY-03**: 队列 worker 容器常驻运行，超时订单/通知任务正常消费
- [x] **DEPLOY-04**: 可调试：容器日志、shell、数据库均可访问，问题可定位
- [x] **DEPLOY-05**: 商城可正常访问：H5、管理后台均可用，注册 → 下单流程走通（支付可后续配置；PC 端不上——2026-09-19 Phase 2 讨论决策：前端静态站全部走 OSS+CDN，PC 预构建产物弃用）
- [x] **DEPLOY-06**: 部署层最小防护（不改源码，仅环境配置）：`APP_DEBUG=false`、安装向导锁定、Nginx 层屏蔽 install 路径

## v2 Requirements

部署完成、实际使用后按需启用（均为配置类，不改源码）：

- **PAY-01**: 微信支付商户号对接（easywechat 配置 + 回调联通，纯配置）
- **MP-01**: 微信小程序构建、提审、发布
- **OPS-01**: 对象存储 OSS/COS + CDN
- **OPS-02**: 备份策略与监控告警
- **UPSTREAM-01**: 建立上游同步工作流（git remote upstream，定期合并官方更新）
- **MKT-01**: 营销功能启用（优惠券/满减等，后台配置）

## Out of Scope

| Feature | Reason |
|---------|--------|
| 大规模源码重构/功能魔改 | 保持与上游同步能力（2026-09-19 澄清：非冻结——小配置/小修复允许，仅禁大改） |
| vendor/ 移出 git、依赖钉版等仓库卫生 | 用户明确不需要；vendor 入库反而简化 Docker 构建 |
| JWT 硬编码密钥、CORS `*` 等代码级修复 | 按"先用后改"策略暂缓；已记录在 `.planning/codebase/CONCERNS.md` 备查 |
| Pro 版功能（多商户/O2O/跨境/批发/分销/IM/砍价/预售） | 本仓库无代码，需要时评估授权 |
| 储值/提现 | 预付卡合规风险 |
| APP 打包、短信通知、多语言、Swoole | 当前无需求 |

## Traceability

Which phases cover which requirements. Updated during roadmap creation.

| Requirement | Phase | Status |
|-------------|-------|--------|
| DEV-01 | Phase 1 | Complete |
| DEV-02 | Phase 1 | Complete |
| DEV-03 | Phase 1 | Complete |
| DEV-04 | Phase 1 | Complete |
| DEV-05 | Phase 1 | Complete |
| DEPLOY-01 | Phase 2 | Complete |
| DEPLOY-02 | Phase 2 | Complete |
| DEPLOY-03 | Phase 2 | Complete |
| DEPLOY-04 | Phase 2 | Complete |
| DEPLOY-05 | Phase 2 | Complete |
| DEPLOY-06 | Phase 2 | Complete |

**Coverage:**

- v1 requirements: 11 total
- Mapped to phases: 11
- Unmapped: 0

---
*Requirements defined: 2026-09-19*
*Last updated: 2026-09-19 — traceability filled after roadmap revision（2 phases: 本地 Docker 开发环境 + 服务器 Docker 化部署）*
