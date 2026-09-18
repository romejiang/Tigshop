# Requirements: FastShop（基于 Tigshop 的自有电商系统）

**Defined:** 2026-09-19
**Core Value:** 商城在国内云服务器上稳定运行，并完成真实交易闭环：浏览商品 → 下单 → 微信支付 → 履约发货。

## v1 Requirements

v1 = 部署上线进入可运营状态。除标注[代码]外，全部为部署/配置类需求，无需新业务开发。

### 环境与部署 (ENV)

- [ ] **ENV-01**: 服务器运行环境就绪（Ubuntu 22.04 + Nginx + PHP 8.3 FPM + MySQL 8.0 + Redis 7.2 + 防火墙规则）
- [ ] **ENV-02**: Tigshop 代码部署到服务器，通过安装向导完成初始化，数据库导入成功
- [ ] **ENV-03**: 已备案域名绑定，HTTPS 证书生效，全站强制 HTTPS
- [ ] **ENV-04**: 队列 worker 常驻运行（systemd 守护 `queue:listen`），超时订单/通知任务正常消费
- [ ] **ENV-05**: 仓库卫生：`vendor/` 与 `.env.production` 移出 git 跟踪，`composer.json` 依赖钉版

### 交易闭环 (TRADE)

- [ ] **TRADE-01**: 用户可浏览商品（分类/搜索/详情）并加入购物车下单
- [ ] **TRADE-02**: 用户可用微信支付完成付款，异步回调正确更新订单状态
- [ ] **TRADE-03**: 微信支付商户号配置完成（easywechat 6.7，证书/公钥模式全套一致）
- [ ] **TRADE-04**: 支付与退款回调地址（`/api/order/pay/notify`、`/api/order/pay/refundNotify`）公网 HTTPS 可达且不被 JWT 拦截
- [ ] **TRADE-05**: 用户可申请退款/售后，商家后台可处理并原路退款
- [ ] **TRADE-06**: 超时未支付订单自动取消（依赖队列 worker）
- [ ] **TRADE-07**: 0.01 元真实支付 + 主动退款全链路演练通过

### 用户体系 (USER)

- [ ] **USER-01**: 用户可用手机号验证码注册/登录
- [ ] **USER-02**: 用户可在微信小程序内授权登录
- [ ] **USER-03**: 用户可管理收货地址
- [ ] **USER-04**: 用户可查看自己的订单历史与物流状态

### 物流 (SHIP)

- [ ] **SHIP-01**: 商家可配置运费模板
- [ ] **SHIP-02**: 商家可配置物流公司，发货时填写运单号
- [ ] **SHIP-03**: 用户可在订单中查看物流信息

### 管理后台 (ADMIN)

- [ ] **ADMIN-01**: 管理员可登录后台，RBAC 权限校验生效
- [ ] **ADMIN-02**: 商品/分类/品牌/SKU/库存管理可用，商品数据完成初始化
- [ ] **ADMIN-03**: 订单管理（发货/退款处理/导出）可用
- [ ] **ADMIN-04**: 基础站点设置完成（名称、Logo、客服、用户协议、备案号）
- [ ] **ADMIN-05**: 后台访问路径已自定义（非默认 `/admin`），默认管理员密码已修改

### 前端发布 (WEB)

- [ ] **WEB-01**: PC 商城上线（仓库预构建产物由 Nginx 直出）
- [ ] **WEB-02**: H5 移动商城上线（Uniapp `build:h5` 产物部署到 `public/mobile/`）
- [ ] **WEB-03**: 移动端首页 DIY 装修基础配置完成
- [ ] **WEB-04**: 微信小程序构建、提审通过并发布（类目"商家自营 > 实物电商"）
- [ ] **WEB-05**: 小程序合法域名配置完成（API 域名 + OSS/CDN 域名）

### 安全加固 (SEC)

- [ ] **SEC-01**: `public/install/` 安装后删除 + `install.lock` + Nginx deny
- [ ] **SEC-02**: [代码] JWT 密钥改为从环境变量读取，移除 `AccessTokenService` 硬编码 key
- [ ] **SEC-03**: [代码] 移除兜底/默认凭据逻辑，管理员密码已更换
- [ ] **SEC-04**: [代码] CORS 从 `*` 收紧为域名白名单
- [ ] **SEC-05**: 敏感接口（如 `/adminapi/common/tool/creat`）在 Nginx 层屏蔽
- [ ] **SEC-06**: 生产配置：`APP_DEBUG=false`，`.env` 权限 0600，密钥随机生成

### 运维就绪 (OPS)

- [ ] **OPS-01**: 对象存储（OSS 或 COS）+ CDN 启用，商品图片走对象存储
- [ ] **OPS-02**: 备份策略就位（代码/数据库/`.env`/上传文件/证书）并演练过一次恢复
- [ ] **OPS-03**: 监控告警就位（云监控 + 队列积压监控 + logrotate）
- [ ] **OPS-04**: 消息通知可用：微信模板消息 + 邮件（下单/发货/签收）

## v2 Requirements

上线后按运营数据决策，全部后台配置启用，无代码开发：

- **MKT-01**: 优惠券 + 满减/满赠启用
- **MKT-02**: 秒杀或拼团（二选一先跑）
- **MKT-03**: 会员等级 + 积分 + 签到
- **NOTF-01**: 阿里云短信通知（签名/模板审核）
- **APP-01**: Uniapp 打包 Android/iOS APP
- **PAY-01**: 支付宝支付接入（SDK 已内置，仅配置）
- **SHIP-01**: 电子面单 + 批量打单（单量上来后）
- **STAT-01**: 销售/访问/会员统计面板深度使用 + 对账单导出

## Out of Scope

| Feature | Reason |
|---------|--------|
| 多商户 B2B2C / O2O / 跨境 / B2B 批发 / 分销 / IM 客服 / 砍价 / 预售 | Tigshop Pro 版功能，本仓库无代码（路由实证），需要时评估授权 |
| 储值/提现 | 单用途预付卡合规风险（资金存管/备案），v1 不开 |
| PC 前台 SSR / 深度定制 | Nuxt3 源码不在本仓库，先用预构建产物 |
| Swoole 协程运行 | PRO 版专属分支（IS_PRO=1），单人运维复杂度不值得 |
| 多语言 | 国内单市场，无需求 |
| 小程序直播 | 依赖小程序后台直播能力，不属于本仓库功能 |

## Traceability

Which phases cover which requirements. Updated during roadmap creation.

| Requirement | Phase | Status |
|-------------|-------|--------|
| ENV-01 | Phase 1 | Pending |
| ENV-02 | Phase 2 | Pending |
| ENV-03 | Phase 2 | Pending |
| ENV-04 | Phase 3 | Pending |
| ENV-05 | Phase 1 | Pending |
| TRADE-01 | Phase 5 | Pending |
| TRADE-02 | Phase 4 | Pending |
| TRADE-03 | Phase 4 | Pending |
| TRADE-04 | Phase 4 | Pending |
| TRADE-05 | Phase 4 | Pending |
| TRADE-06 | Phase 3 | Pending |
| TRADE-07 | Phase 4 | Pending |
| USER-01 | Phase 5 | Pending |
| USER-02 | Phase 6 | Pending |
| USER-03 | Phase 5 | Pending |
| USER-04 | Phase 5 | Pending |
| SHIP-01 | Phase 5 | Pending |
| SHIP-02 | Phase 5 | Pending |
| SHIP-03 | Phase 5 | Pending |
| ADMIN-01 | Phase 3 | Pending |
| ADMIN-02 | Phase 5 | Pending |
| ADMIN-03 | Phase 5 | Pending |
| ADMIN-04 | Phase 5 | Pending |
| ADMIN-05 | Phase 3 | Pending |
| WEB-01 | Phase 5 | Pending |
| WEB-02 | Phase 5 | Pending |
| WEB-03 | Phase 5 | Pending |
| WEB-04 | Phase 6 | Pending |
| WEB-05 | Phase 6 | Pending |
| SEC-01 | Phase 2 | Pending |
| SEC-02 | Phase 3 | Pending |
| SEC-03 | Phase 3 | Pending |
| SEC-04 | Phase 3 | Pending |
| SEC-05 | Phase 3 | Pending |
| SEC-06 | Phase 2 | Pending |
| OPS-01 | Phase 5 | Pending |
| OPS-02 | Phase 7 | Pending |
| OPS-03 | Phase 7 | Pending |
| OPS-04 | Phase 7 | Pending |

**Coverage:**
- v1 requirements: 39 total
- Mapped to phases: 39
- Unmapped: 0


---
*Requirements defined: 2026-09-19*
*Last updated: 2026-09-19 after roadmap creation (traceability filled; v1 count corrected 33 → 39)*
