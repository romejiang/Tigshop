# FastShop — 基于 Tigshop 的自有电商系统

## What This Is

基于开源电商系统 Tigshop（PHP 版，ThinkPHP 8）部署并二次开发的国内实物零售商城。核心策略是**先部署上线、在真实运营中迭代细节**，而不是预先规划大量定制开发——运营中发现的改进点进入后续 milestone 处理。

## Core Value

商城在国内云服务器上稳定运行，并完成真实交易闭环：浏览商品 → 下单 → 微信支付 → 履约发货。

## Business Context

- **Customer**: 国内消费者（C 端实物零售），运营方为项目所有者本人
- **Revenue model**: 商品销售收入
- **Success metric**: 上线后完成首笔真实微信支付订单
- **Strategy notes**: 先跑通最小闭环再迭代；不猜测需求，运营中收集

## Requirements

### Validated

Tigshop 开源版开箱即用的能力（2026-09-19 代码库映射确认）：

- ✓ 商品/分类/品牌/库存管理 — 现有（`php/app/adminapi/` + `php/app/api/`）
- ✓ 订单全流程（购物车/下单/支付/售后/退款） — 现有
- ✓ 会员体系（注册/登录/地址/余额/收藏） — 现有
- ✓ 管理后台 SPA（Vue3 + Element Plus） — 现有 `view/Tigshop-Admin/`
- ✓ 移动端商城（Uniapp 源码，可编译 H5/微信小程序/App） — 现有 `view/Tigshop-Uniapp/`
- ✓ PC 商城前台 — 现有编译产物 `php/public/pc/`（Nuxt3 SSR 构建；**源码不在本仓库**）
- ✓ 微信生态 SDK（easywechat 6.7：小程序登录/微信支付/公众号） — 依赖已内置，待配置
- ✓ 安装向导与队列/任务体系（think-queue + Redis） — 现有 `php/public/install/`、`php/app/job/`

### Active

v1 目标：完整部署上线，进入可运营状态。

- [ ] 服务器运行环境搭建（PHP 8.0+ / MySQL 5.7+ / Redis 5+ / Nginx）
- [ ] Tigshop 安装初始化（install 向导 / `.env` / 数据库导入）
- [ ] 域名绑定 + HTTPS 证书
- [ ] 管理后台上线可用
- [ ] PC 商城上线（先用编译产物；源码获取方式部署阶段确认）
- [ ] H5 移动商城上线（Uniapp 源码构建）
- [ ] 微信小程序构建、提审、发布
- [ ] 微信支付商户号对接，跑通真实支付与退款
- [ ] 上线前安全加固（处理 CONCERNS.md：硬编码 JWT 密钥、CORS 全开放、安装脚本风险等）

### Out of Scope

- B2B2C 多商户 / O2O 多门店 / 跨境多语言 / B2B 批发 — Tigshop Pro 版功能，开源版不含，需要时再评估授权
- Java 版后端 — 本仓库 `java/` 仅为占位目录，技术栈已选定 PHP
- 支付宝 / PayPal — 首发仅微信支付，后续按运营需求接入
- 预先的大规模定制开发 — 与"先运营后迭代"策略冲突，刻意排除
- PC 前台深度定制 — 源码不在本仓库，先以编译产物 + 后台装修能力满足

## Context

- **代码库地图**: `.planning/codebase/`（7 份文档，2026-09-19 映射，基线 commit `a182f168`）
- **官方开发文档离线镜像**: `docs/www.tigshop.com/course/tigshopkf/index.html`（35 篇，含系统结构、数据库结构、前后端开发指南）
- **技术栈**: PHP 8.0+ / ThinkPHP 8（后端），Vue3 + Vite + Element Plus（Admin），Uniapp + uview-plus（移动端），MySQL + Redis（数据层）
- **已有资源**: 国内云服务器、已备案域名、微信小程序账号、微信支付商户号 —— 无采购/注册类阻塞项
- **已知风险**: 见 `.planning/codebase/CONCERNS.md`（硬编码 JWT 密钥、CORS `*`、安装脚本 SQL 注入、vendor 随仓库提交等），部署阶段逐项处理

## Constraints

- **Tech stack**: PHP 版（ThinkPHP 8）— 用户明确选择，不考虑 Java 版
- **Licensing**: Apache-2.0，"Powered by Tigshop" 版权标识原则上需保留（购买授权可后台隐藏）
- **Payment**: 首发仅微信支付（商户号已就绪）
- **Region**: 国内云服务器 + 已备案域名，无跨境需求

## Key Decisions

| Decision | Rationale | Outcome |
|----------|-----------|---------|
| 选用 Tigshop PHP 版做底座 | 100% 开源无加密、企业级功能闭环、避免从零开发 | — Pending |
| 先部署后迭代（运营驱动需求） | 用户明确策略：真实运营中发现改进点，避免猜测式开发 | — Pending |
| 首发仅微信支付 | 最小交易闭环；支付宝/PayPal 依赖已内置，按需启用 | — Pending |
| PC 前台先用编译产物 | Nuxt3 源码不在本仓库；后台装修能力先行满足品牌需求 | — Pending |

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
*Last updated: 2026-09-19 after initialization*
