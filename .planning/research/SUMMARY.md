# Project Research Summary

**Project:** FastShop (Tigshop PHP edition) — 自运营单商户实物电商国内生产上线
**Domain:** 中国 C 端实物零售电商（PHP / ThinkPHP 8 / Vue3 / Uniapp）
**Researched:** 2026-09-19
**Confidence:** HIGH

## Executive Summary

这是一个**已有成熟代码库（Tigshop 开源版）需要部署上线**的项目，不是从零开发。研究的核心结论是：应用栈（ThinkPHP 8 / Vue3 / Uniapp）由上游固定，v1 的工作不是写业务代码，而是**把一套经过验证的国内云服务器部署拓扑跑通，并完成安全加固与微信生态对接**。开源版的"单商户 B2C 主流程 + 基础营销 + 装修 + 财务 + 权限"开箱即用；Pro 专属能力（多商户、O2O、跨境、分销、IM、砍价、预售）在仓库代码里没有路由入口，等同于不存在，不要纳入 v1。

**推荐方案：** 单机 All-in-One 拓扑（阿里云/腾讯云 2C4G ESSD + Ubuntu 22.04 + Nginx + PHP 8.3 FPM + MySQL 8.0 + Redis 7.2 + systemd 守护 `queue:listen`），单域名承载 PC/H5/admin/API，构建与运行分离（Node 22.12.0 仅在开发机/CI）。对象存储 + CDN 从首发就启用。明确不上 Swoole、不上 Apache、不上 Node 24、不装宝塔面板。

**关键风险与对策：** 四个会直接导致上线翻车 / 资金风险 / 被微信拒审的坑必须在 go-live 前关闭：(1) `public/install/` 残留 → 安装脚本含 SQL 注入面且可被重放，安装完即删并加 Nginx deny；(2) 硬编码 JWT 密钥 + 默认 admin123321 → 改为读 `env('JWT_SECRET')` 并轮换 `.env` 里的 `SECRET`；(3) CORS `*` + `Allow-Credentials: true` → 上线前恢复 origin allow-list；(4) 微信小程序类目误选"电商平台"被要求 EDI → 选"商家自营 > 实物电商"并清理所有"入驻/招商"字样。微信支付对接时还要在"平台证书模式 vs 公钥模式"上二选一全套一致，并用 0.01 元真实支付 + 主动退款把全链路跑一遍。

## Key Findings

### Recommended Stack

部署栈围绕"国产云 + LEMP + 对象存储"的国内电商标配；所有应用层组件由上游锁定，研究仅覆盖服务器与运行时。详见 `STACK.md`。

**Core technologies:**
- **阿里云 ECS / 腾讯云 CVM 2C4G ESSD** — 单机起步的最小舒适水位
- **Ubuntu 22.04 LTS** — 生态最全，5 年安全更新
- **PHP 8.3 FPM + Nginx 1.24+** — 安装脚本硬性要求 PHP ≥ 8.2；8.3 是 PECL 扩展生态最成熟版本；Swoole 不上首发
- **MySQL 8.0 (utf8mb4)** — 5.7 已 EOL；优先云 RDS
- **Redis 7.2 (AOF everysec + noeviction + requirepass)** — 同时承担 cache + queue + JWT 黑名单；**不能**用 `allkeys-lru`
- **Node 22.12.0 LTS（仅构建机/CI）** — 官方钉版；生产服务器不装 Node
- **systemd 守护 `queue:listen`** — 队列 worker 必须常驻，否则短信/超时订单/退款后续全部静默失效
- **云厂商 OSS/COS + CDN** — 商品图不进本地磁盘
- **云厂商免费 DV 证书** — 单域名首选

**红线：** 不上 PHP 8.4、MySQL 5.7、CentOS 7、Apache、Swoole 首发、Node 24+、宝塔面板。

### Expected Features

Tigshop 开源版的 Table Stakes 覆盖完整购物闭环。**v1 不需要为任何一项写业务代码**，只需要初始化数据 + 配置第三方账号 + 构建前端。详见 `FEATURES.md`。

**Must have (v1 上线必备 — 仅配置，不写代码):**
- 商品分类/品牌/CRUD + SKU + 库存 + 批量上传
- 购物车 → 下单 → 微信支付 → 异步回调 → 退款全链路
- 用户注册/登录（手机验证码 + 微信授权 + 小程序登录）
- 收货地址 + 运费模板 + 物流公司
- 退款申请 + 售后（仅退款/退货退款/换货）
- 管理后台 RBAC + 基础站点设置 + 客服外链

**Should have (上线后 1-2 周逐个启用 — 全部后台配置):**
- 移动端 DIY 装修 + 首页分类栏
- 优惠券 + 满减/满赠
- 短信/邮件/微信模板消息（下单/发货/签收）
- 销售/访问/会员三大统计面板 + 对账单导出

**Defer (上线 1 个月后按真实数据决策):**
- 秒杀 / 拼团（二选一先跑）
- 会员等级 + 积分 + 签到
- 储值
- 电子面单 + 批量打单

**明确不在 v1:** APP 打包、文章 SEO 站、商品询价、企业认证、提现、支付宝/PayPal、小程序直播、多语言、Swoole、自研分销/砍价。

### Architecture Approach

单机 All-in-One 拓扑：Nginx 唯一入口 → PHP-FPM 跑 ThinkPHP 双应用（adminapi + api）→ MySQL + Redis（均 bind 127.0.0.1）→ systemd 守护 `queue:listen`。三个前端全部为静态产物，由 Nginx 直出；构建在本地/CI 完成。单域名方案：`/` → PC 静态，`/admin` → admin SPA，`/mobile` → H5，`/api|/adminapi` → PHP-FPM。微信回调（`/api/order/pay/notify`、`/api/order/pay/refundNotify`）必须公网 HTTPS 可达且不被 JWT 拦截。详见 `ARCHITECTURE.md`。

**Major components:**
1. **Nginx** — TLS 终止 + 静态资源 + URL rewrite + 反代 PHP-FPM
2. **PHP-FPM 8.3** — ThinkPHP 8 双应用
3. **MySQL 8.0** — 主数据库，utf8mb4
4. **Redis 7.2** — 缓存 + 队列 + JWT 黑名单
5. **systemd queue worker** — 消费 `app/job/`
6. **静态前端 ×3** — pc / admin / mobile
7. **构建机** — 本地或 CI，Node 22.12.0
8. **对象存储 + CDN**

### Critical Pitfalls

1. **残留 `public/install/` 目录** — 安装脚本含 SQL 注入面且可被重放。安装完立即 `rm -rf` + Nginx deny。
2. **硬编码 JWT 密钥 + 默认 admin123321** — `AccessTokenService.php:25/73/92` 硬编码 key。部署前改为读 `env('JWT_SECRET')`，首次登录改 admin 密码。
3. **CORS `*` + `Allow-Credentials: true` 同时开启** — 教科书级 CSRF。上线前恢复 origin allow-list。
4. **微信小程序类目误选"电商平台"** — 平台模式要求 EDI 证。选"商家自营 > 实物电商"，清理"入驻/招商"字样。
5. **微信支付证书/公钥模式混用** — `Illegal base64 character 2d` 都是证书类型传错的信号。二选一全套一致；上线前用 0.01 元真实支付 + 退款演练。
6. **think-queue worker 未启动** — 短信/订单超时/退款后续全部静默失效。systemd 守护是 v1 必配项。

## Implications for Roadmap

v1 建议拆为 **7 个阶段**：

### Phase 1: 服务器环境基线 + 仓库卫生
**Rationale:** 所有后续阶段的运行时前提；同时把 vendor/、`.env.production` 等仓库卫生问题在第一次部署前清掉。
**Delivers:** Ubuntu 22.04 + Nginx + PHP 8.3 FPM + MySQL 8.0 + Redis 7.2 + systemd + 防火墙；`.gitignore` 排除 vendor/ 与 `.env.production`；composer.json 钉版 `topthink/framework=8.0.3`。
**Avoids:** Pitfall #11 #15 #19 #17 #20

### Phase 2: Tigshop 部署 + HTTPS + 初始化数据
**Rationale:** 安装脚本 + `.env` 生成是首次跑通的关键节点；安装完立即删 `install/` 是 security blocking 项；HTTPS 是微信回调前提。
**Delivers:** 代码部署；`.env` 由脚本渲染（0600、`JWT_SECRET` 随机生成、`APP_DEBUG=false`）；安装后 `rm -rf install/` + `install.lock`；云厂商免费 DV 证书 + Nginx 站点。
**Avoids:** Pitfall #1 #12，#2 一部分

### Phase 3: 队列 worker + 管理后台 + 安全加固
**Rationale:** 队列 worker 是"静默失效"风险最高的组件；安全加固按 `PROJECT.md` 是 go-live blocking，但与 Phase 4 解耦以减少阻塞。
**Delivers:** systemd 守护 `tigshop-queue@1/2`；`AccessTokenService` 改读 `env('JWT_SECRET')`；admin 密码 + 兜底密码移除；CORS allow-list；`/adminapi/common/tool/creat` 在 Nginx 层 404；后台路径改为 `admin_xxx` 重打包。
**Avoids:** Pitfall #2 #3 #8 #18 #22

### Phase 4: 微信支付对接 + 异步回调联通
**Rationale:** 交易闭环核心；短信签名/模板审核有 1-7 天周期，本阶段开头并行启动。
**Delivers:** easywechat 6.7 配置（证书/公钥二选一）；`/api/order/pay/notify` + `refundNotify` 公网可达；0.01 元真实支付 + 退款全链路演练；短信签名 + 模板提交审核。
**Avoids:** Pitfall #5 #14 #16

### Phase 5: H5 + PC 商城上线
**Rationale:** PC 用仓库已有 Nuxt3 CSR 产物零成本；H5 需要 Uniapp 构建；两者都依赖 Phase 2 的 HTTPS。
**Delivers:** `php/public/pc/` 由 Nginx 服务；Uniapp `build:h5` 上传到 `php/public/mobile/`；移动端 DIY 装修基础配置；商品/SKU/分类/品牌初始化；运费模板。
**Avoids:** Pitfall #13 #9 #23

### Phase 6: 微信小程序提审
**Rationale:** 审核周期不可控，应尽早启动；与 Phase 5 可并行；类目选择和"入驻/招商"字样清理必须在提审前完成。
**Delivers:** `build:mp-weixin` → 开发者工具上传 → 公众平台提审；服务类目选"商家自营 > 实物电商"；清理"入驻、招商、开店、商户"字样；合法域名（含 OSS/CDN）配置；真机预览验证；模板消息同步。
**Avoids:** Pitfall #4 #6
**Research flag:** 建议跑 `/gsd-plan-phase --research-phase`，微信审核政策持续变化。

### Phase 7: 上线前安全加固 + 运营就绪 + 监控
**Rationale:** go-live blocking checklist 收口；备份策略 + 监控告警 + 对象存储 CDN 在运营开始前一就位。
**Delivers:** Go-live checklist 全量过一遍；OSS/COS + CDN 启用；云监控告警；队列积压监控；logrotate；备份策略（代码 + 数据库 + `.env` + `runtime/certs/` + `public/upload/`）演练一次恢复；端到端真实交易最终验证。
**Avoids:** 所有 Critical Pitfalls 的最终防线

### Phase Ordering Rationale

- **Phase 1-2 串行**：环境是代码部署的前提；HTTPS 是微信回调前提。
- **Phase 3 与 Phase 2 可部分并行**：JWT/CORS 代码修改可在开发机提前做。
- **Phase 4 必须在 Phase 2 之后**：HTTPS 是微信回调前提；队列 worker 必须在支付联调前就位。
- **Phase 5 与 Phase 6 可并行**：H5/PC 不阻塞小程序提审；小程序审核周期不可控。
- **Phase 7 是 go-live 最后闸门**。

### Research Flags

**Phases likely needing deeper research during planning:**
- **Phase 4 （微信支付对接）:** 微信支付"公钥模式 vs 平台证书模式"演进仍在变化，需结合最新微信支付文档实测。
- **Phase 6 （小程序提审）:** 微信小程序类目规则、审核政策、合法域名规则持续演进。
- **Phase 2 （初始化）:** Tigshop cron 调度机制需读 `CronsService.php` 实测；PC 前台 `php/public/pc/` 是纯静态 CSR 还是真 SSR 需验证。

**Phases with standard patterns (skip research-phase):**
- **Phase 1 （环境基线）:** 教科书级配置，STACK.md 已给出完整命令清单。
- **Phase 3 （加固）:** 行动明确，已在 PITFALLS.md / CONCERNS.md 中逐条列出。
- **Phase 5 (H5/PC 上线）:** 标准构建产物上传流程。
- **Phase 7 （收尾）:** Checklist 驱动。

## Confidence Assessment

| Area | Confidence | Notes |
|------|------------|-------|
| Stack | HIGH | 版本钉版来自安装脚本硬性拦截 + 官方文档；PHP 8.3 / MySQL 8.0 / Redis 7.2 / Node 22 都有官方/云厂商背书 |
| Features | HIGH | 功能清单来自代码路由实证，不是 README 营销话术 |
| Architecture | HIGH | 拓扑来自官方部署文档原文 + 本仓库代码核实 |
| Pitfalls | HIGH | 12 个 Critical 全部有官方 FAQ / 论坛故障帖 / CONCERNS.md 三方交叉印证 |

**Overall confidence:** HIGH

### Gaps to Address

- **Tigshop cron 调度机制：** `Crons` 模型存在但 dispatcher 未找到；**Phase 2 需读 `CronsService.php` 实测**。
- **PC 前台运行模式：** `php/public/pc/` 是 Nuxt3 构建产物，需确认 CSR vs SSR；**Phase 2 验证 `_nuxt/` 是否有 server 入口**。
- **服务器规格 2C4G 实测验证：** 未实测 Tigshop 实际内存占用；上线后按监控调整。
- **vendor/ 出 git 的迁移路径：** 仓库当前 vendor/ 306MB 已提交；**Phase 1 决策**。
- **微信"商家自营"类目当前具体要求：** 政策在演进，**Phase 6 提审前查最新微信官方文档**。
- **微信支付公钥 vs 平台证书模式现状：** **Phase 4 实测**决定走哪条路。

## Sources

### Primary (HIGH confidence)
- Tigshop 安装向导 `php/public/install/index.php:96-98`
- Tigshop `.example.env`、`config/app.php`、`config/queue.php`、`config/swoole.php`、`config/database.php:56`、`config/filesystem.php`
- Tigshop 路由实证 `php/app/adminapi/route/*.php`、`php/app/api/route/*.php`
- 本仓库 `.planning/codebase/CONCERNS.md`
- 官方部署文档 https://www.tigshop.com/course/tigshop-php/7967185949630559264
- 官方技术栈要求 https://www.tigshop.com/course/tigshop-php/227260428699149653
- 官方 FAQ 五篇（部署失败 / Swoole / 小程序 / 图片上传 / 短信）
- 离线开发文档镜像 `docs/www.tigshop.com/course/tigshopkf/`

### Secondary (MEDIUM confidence)
- 微信支付商户平台 APIv3 文档 https://pay.weixin.qq.com/doc/v3/merchant/4012068086
- PHP Supported Versions https://www.php.net/supported-versions.php
- Tigshop 论坛真实故障帖（post/617468846842115153、post/337611173584265838）
- think-queue 上游 issue https://github.com/top-think/think-queue/issues/79
- Context7 `/top-think/framework`、`/swoole/docs`

### Tertiary (LOW confidence — 已交叉验证或留待 phase 实测)
- 小程序商城资质指南（知乎专栏）
- 电商小程序 EDI/ICP 区别（中企百通）
- CRMEB 小程序审核失败常见原因

---
*Research completed: 2026-09-19*
*Ready for roadmap: yes*
