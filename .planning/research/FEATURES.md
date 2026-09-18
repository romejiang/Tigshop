# Feature Landscape — Tigshop 开源单商户版

**Domain:** 国内 C 端实物零售电商（基于 Tigshop 5.2 开源版 / PHP / ThinkPHP 8）
**Researched:** 2026-09-19
**Research mode:** Ecosystem — 基于本仓库代码（admin/api 路由、composer 依赖、模型）+ 官方 README + 离线开发文档镜像
**Overall confidence:** HIGH（功能列表来自代码路由的实证，不是文档宣传）

## 核心判断（一句话）

Tigshop 开源版的"单商户 B2C 主流程 + 基础营销 + 装修 + 财务 + 权限"是**真正开箱即用**的，需求阶段应当聚焦**部署、配置、初始化数据**，而不是规划新功能开发。Pro 专属能力（多商户、多门店 O2O、跨境、B2B 批发、分销、IM 客服、砍价、预售）在本仓库**没有 admin/api 路由入口**，等同于不存在，不要纳入 v1 规划。

> 注：`php/app/model/{merchant,vendor,salesman}/` 下的模型类是跨版本共享代码残留的 ORM 映射，**没有对应路由、控制器、服务暴露**，不可误读为"开源版内含多商户/分销"。

---

## Table Stakes（部署后必须工作 = 购物闭环最低可用集）

这些功能缺失或坏掉 = 商城不可用。v1 验收的核心。

| 功能 | 为什么必需 | 复杂度 | 代码证据 / 备注 |
|------|-----------|--------|----------------|
| 商品分类 / 品牌 / 商品 CRUD | 无商品即无商城 | 低 | `adminapi/route/product.php`（brand/category/product/productGroup/productAttributes/productServices）|
| SKU 多规格 + 库存 + 库存日志 | 实物电商基本盘 | 低 | `productInventoryLog`、`productAttributesTpl` 路由 |
| 商品批量上传/导出/批量编辑 | 初始化数据必备 | 低 | `productBatch` 路由（`productBatchDeal`/`productBatchModify`/`downloadTemplate`）|
| 商品评论/回复 | C 端决策要素 | 低 | `product.comment` 路由 |
| 购物车（增删改、勾选、清空、券试算）| 交易入口 | 低 | `api/route/cart.php` |
| 下单结算（收货地址、配送方式、可用支付方式）| 交易核心 | 低 | `api/route/order.php` 的 `order.check` 组 |
| 在线支付（微信扫码/公众号/小程序/H5）| 收钱必备 | 中 | `order.pay` + easywechat 6.7 依赖；需商户号配置 |
| 支付/退款异步回调 | 与微信对账正确性 | 中 | `order.pay/notify`、`order.pay/refundNotify` |
| 用户注册/登录/手机验证码/邮箱验证码 | 账户体系 | 低 | `user.login/signin`、`sendMobileCode`、`sendEmailCode` |
| 微信网页授权 + 小程序登录 | 微信生态入场券 | 中 | `getWxLoginUrl`、`getWxLoginInfoByCode`、`wechatServer`、`getMobile`（encryptedData 解密）|
| 收货地址 CRUD + 默认地址 | 履约基础 | 低 | `user.address/*` |
| 订单列表/详情/取消/确认收货/物流查看 | 售后自服务 | 低 | `user.order/*` |
| 退款申请（用户侧）+ 退款审核（管理侧）| 资金闭环 | 中 | `finance.refundApply`、`user.aftersales` |
| 售后服务（仅退款/退货退款/换货）| 合规+信任 | 中 | `order.aftersales/*` 完整生命周期 |
| 运费模板 + 配送方式 + 地区 | 实物履约 | 低 | `setting.shippingTpl`、`setting.shippingType`、`setting.region` |
| 物流公司 + 电子面单 | 打单发货 | 中 | `setting.logisticsCompany`、`order.order/orderWayBill`、`print.printer` |
| 管理后台登录 + RBAC 角色权限 | 运营基础 | 低 | `authority.adminUser`、`authority.adminRole`、`authority.authority` |
| 后台登录验证码 + JWT | 安全基线 | 低 | `common.verification/captcha`、`middleware/JWT.php`（注意 JWT 密钥硬编码，见 CONCERNS）|
| 基础站点设置（店名/Logo/客服/协议/SEO）| 品牌落地 | 低 | `setting.config` 的 `basicSettings`/`kefuSettings`/`saveLoginProtocol` 等 |
| 消息通知（短信/邮件/小程序模板消息/公众号模板消息）| 履约沟通 | 中 | `setting.messageType`（含 `miniProgramMessageTemplate`、`wechatMessageTemplate` 生成/同步）|
| 相册/图床 + 视频素材库 | 商品图文依赖 | 低 | `setting.gallery`、`setting.galleryPic`、`setting.galleryVideo`、`setting.album` |
| 操作日志 + 访问日志 | 审计合规 | 低 | `authority.adminLog`、`sys.accessLog` |
| 缓存清理 | 运营自助 | 低 | `common.cacheManage/cleanup` |
| 数据字典（地区/区号）| 国际化字段兜底 | 低 | `setting.region`、`setting.areaCode` |

**结论**：v1 不需要为上述任何一项写业务代码，只需要**初始化数据 + 配置第三方账号 + 构建前端**。

---

## Admin-Configurable Differentiators（后台配置即可启用，无需代码）

这些是"运营差异化武器"，全部走管理后台开关/表单，不写代码。首发不必须，但应在 v1 完成部署后**逐个灰度启用**以拉动复购。

| 功能 | 价值 | 复杂度（配置侧）| 入口 |
|------|------|---------------|------|
| 页面装修（PC + 移动 DIY 拖拽）| 品牌差异化首页/分类页 | 低 | `decorate.decorate`、`decorate.mobileDecorate`、`decorate.mobileCatNav`、`decorate.pcCatFloor`、`decorate.pcNavigation`；支持草稿/发布/复制/设为首页/导入导出 |
| 优惠券（满减/折扣/无门槛，可领可发）| 拉新+复购基础 | 低 | `promotion.coupon` |
| 限时折扣（timeDiscount）| 临促 | 低 | `promotion.timeDiscount` |
| 秒杀（seckill）| 引流爆品 | 中 | `promotion.seckill` |
| 拼团（productTeam）| 社交裂变 | 中 | `promotion.productTeam` |
| 满减满赠 + 赠品（productPromotion + productGift）| 提客单 | 低 | `promotion.productPromotion`、`promotion.productGift`（含冲突检测 `conflictList`）|
| 积分体系（积分商品 + 签到 + 积分日志）| 留存 | 中 | `promotion.pointsExchange`、`promotion.signInSetting`、`user.userPointsLog` |
| 会员等级 + 等级权益 | LTV 分层 | 中 | `user.userRank`、`user.userRankLog`、`user.user/levelList`、`levelInfo` |
| 储值/余额（充值设置 + 余额支付 + 余额日志）| 锁客 | 中 | `promotion.rechargeSetting`、`finance.userRechargeOrder`、`finance.userBalanceLog` |
| 会员企业认证（B 端买家资质）| 可选；单商户 B2C 一般用不到 | 低 | `user.userCompany` |
| 提现（用户余额提现申请 + 审核）| 配合分销/返佣；不开分销就用不上 | 中 | `finance.userWithdrawApply`、`user.withdrawApply` |
| 文章/帮助中心/资讯 | SEO + 信任 | 低 | `content.article`、`content.articleCategory` |
| 友情链接 | SEO | 低 | `setting.friendLinks` |
| 商品分组 / 商品服务（如"7天无理由"）/ 电子卡券（eCard）| 行业化增强 | 低 | `product.productGroup`、`product.productServices`、`product.eCardGroup`/`product.eCard` |
| 商品询价（用户提交 + 后台回复）| 高客单/批发气味场景可用；否则关闭 | 低 | `product.priceInquiry` |
| 开屏广告 + 首页分类栏 + 移动端导航 | 第一屏体验 | 低 | `api/decorate/discrete/getOpenAdvertising`、`home.mobileCatNav`、`home.mobileNav` |
| 客服配置（外链/企业微信客服 ID）| 无 IM 时的兜底 | 低 | `setting.config/kefuSettings`、`home.getCustomerServiceConfig` |
| 邮件模板 + 测试邮件 | 通知链路 | 低 | `setting.mailTemplates`、`setting.config/sendTestEmail` |
| 第三方登录（OAuth，含微信/QQ/微博等 socialite 驱动）| 降低注册门槛 | 中 | `user.oauth/render/:source`、`callback/:source`（依赖 overtrue/socialite）|
| 主题风格 / 主题切换 / 分类页装修 | 视觉 | 低 | `setting.config/themeStyleSettings`、`saveLayoutThemeSwitch`、`categoryDecorateSettings` |
| 小程序直播对接（仅同步直播间列表，不开播控）| 微信生态营销 | 中 | `promotion.wechatLive`（同步直播间，不开源版不带推流）|
| 打印管理（电子面单/小票打印机 + 模板）| 履约提效 | 中 | `print.printer`、`print.printConfig`、`order.orderPrint`、`order.orderPrintBill`、`order.printSeveral` |
| 销售/访问/会员三大统计面板 | 数据运营 | 低 | `panel.salesStatistics`（销售/明细/指标/排行）、`panel.statisticsAccess`、`panel.statisticsUser` |
| 账户资金面板 | 财务自查 | 低 | `finance.accountPanel` |
| 对账单（导出 + 统计）| 财务对账 | 低 | `finance.statement` |
| 发票（订单发票申请 + 增票资质审核）| 合规 | 低 | `finance.orderInvoice`、`finance.userInvoice` |
| 交易日志 + 退款记录查询 | 财务审计 | 低 | `finance.payLog`、`finance.refundLog` |
| APP 版本管理（如下发升级提示）| 仅当打包 App 时有用 | 低 | `setting.appVersion` |
| 授权管理（去版权）| 购买授权后隐藏 "Powered by Tigshop" | 低 | `setting.licensed` |
| 商户配置 / 店铺配置 / 结算分账配置 | 单商户版多数项置灰或仅默认值 | 低 | `setting.config/merchantSettings`、`shopSettings`、`profitSharingSettings`（开源版走通默认即可）|
| 计划任务（crons）| **路由被注释**，不建议自行开启；用 think-queue + crontab 替代 | 低 | `setting.php` 中 crons 组被注释 |

---

## Pro-Edition Boundaries（明确不在本仓库，v1 不要规划）

以下功能在 README 宣传属于 Pro 或更高版本；代码路由中**没有对应入口**，不在开源版可用范围。如需，应走官方授权渠道，而不是自研。

| Pro 能力 | 证据 | 何时再评估 |
|---------|------|-----------|
| **B2B2C 多商户入驻**（商户入驻、店铺独立后台、平台分账） | `adminapi/route/` 无 merchant/shop 管理路由；仅 model 残留 | 业务模式从单店转平台时 |
| **O2O 多门店**（门店库存、POS、自提点、同城配送、LBS、社区团购）| 无 route；无门店/自提/配送范围模型 | 开线下门店时 |
| **S2B2C 供应商 / 一件代发** | 无 vendor 路由（仅 model 残留）；`product.vendorProductImport` 是单向"从供应商导品"，非完整供应商体系 | 找货源代发时 |
| **B2B 批发**（阶梯价、起批量、账期、对公汇款、企业认证价隐藏）| 无对应路由；`userCompany` 仅是认证登记，不带价格策略 | 接企业客户时 |
| **跨境多语言/多货币**（15+ 语言、汇率、PayPal/Stripe、国际物流、GDPR）| 无语言包切换路由；`common.currency/getCurrency` 仅读单币种 | 出海时（本项目 Out of Scope）|
| **多级分销 / 分销中心 / 推广海报** | 无 route；`model/salesman/` 为残留 | 要做社交裂变时 |
| **砍价（bargain）** | 全仓库无路由 | 营销裂变时 |
| **预售（定金尾款）** | 无路由 | 低库存试水时 |
| **内置 IM 客服** | 无 chat/im 路由；开源版用 `kefu` 外链（企业微信客服 ID）| 客服量大时 |
| **直播带货完整闭环** | 仅 `promotion.wechatLive` 同步直播间元数据，不含直播管理后台 | 微信小程序直播启用时，官方小程序后台已够用 |

---

## Anti-Features（刻意不要做的事）

与"先部署上线、运营中迭代"策略一致，这些动作在 v1 阶段**主动规避**。

| Anti-Feature | 为什么避免 | 替代做法 |
|--------------|-----------|---------|
| 自己实现分销/拼团进阶版/砍价 | 开源版已含拼团；分销是 Pro 领域，自研=踩坑+法律风险（多级分销合规）| 用开源版自带的拼团/秒杀/优惠券，跑通再说 |
| 在 v1 内嵌 IM 客服系统 | 自建 IM 成本高；企业微信客服已经够用且免费 | 配置 `kefuSettings` 指向企业微信客服 |
| 自己写电子面单/打单 | 开源版已含 `print.printer` + `orderWayBill`，但依赖物流公司授权 | 先手工填单号；日均单量上 20 再开通电子面单 |
| 二次开发 PC 前台源码 | Nuxt3 源码不在仓库（PROJECT.md 已记）；手改编译产物不可维护 | 用后台装修 (`decorate.pcNavigation`、`pcCatFloor`、DIY 装修） 满足品牌差异化 |
| v1 启用计划任务（crons）admin 路由 | 路由代码被官方注释，开启等于维护半成品 | 用 `php think queue:work` + crontab 官方做法 |
| 首发接入支付宝/PayPal/YaBandPay/云支付 | PROJECT.md 明确首发仅微信；多支付=多对账=多故障点 | 微信支付跑通后再按需启用（代码已内置 SDK）|
| v1 做分销/会员储值大额返现 | 涉及预付卡合规风险，单人店业务不值当 | 仅启用积分 + 优惠券等无资金池风险的营销 |
| v1 启用"商品询价" | 与实物零售自助下单心智冲突 | 关闭入口，避免运营漏回留言 |
| v1 启用"会员企业认证" | 单商户 B2C 场景用不上 | 不开启；后续接企业客户再说 |
| v1 启用"提现" | 没有分销/返佣场景时，用户余额提现只有出金风险 | 后台不开提现入口；`userWithdrawApply` 留空 |
| 开启 Swoole + `IS_PRO=1` | `config/app.php` 中 `IS_PRO` 默认 0；开启会进入 Swoole 协程分支，单人运维成本陡增 | 走 PHP-FPM + Nginx，队列用 `queue:listen` |
| 自行拼接 `vendor/` 下 merchant/salesman 模型 | 模型残留没有控制器和路由，拼接=踩雷 | 忽略；当 Pro 功能需要时直接购买授权 |

---

## Feature Dependencies（启用前必须就位的前置条件）

```
微信支付 (order.pay)
  ├─ 需要：微信支付商户号 + API 密钥 + 证书（setting.config/saveWechatPay）
  ├─ 需要：HTTPS 域名（微信回调强制）
  ├─ 需要：easywechat 配置 (config 支付组)
  └─ 触发：queue 消费者运行（refund/pay 异步任务）

小程序发布
  ├─ 需要：微信小程序账号（已有）
  ├─ 需要：后端 HTTPS 上线（request 合法域名）
  ├─ 需要：easywechat 配置（appid/secret）
  ├─ 需要：消息模板 → setting.messageType/miniProgramMessageTemplate 生成 + sync
  └─ 依赖：Uniapp 源码构建产物上传 + 微信审核

H5 / 公众号
  ├─ 需要：微信公众号（订阅号/服务号）+ 已认证（JS-SDK / 网页授权）
  ├─ 需要：公众号服务器配置 → user.login/wechatServer
  └─ 需要：模板消息 → setting.messageType/wechatMessageTemplate

电子面单 / 打印
  ├─ 需要：物流公司账号（顺丰/中通等）月结账号
  ├─ 需要：setting.logisticsCompany 配置
  └─ 需要：print.printer 设备接入（可选，否则 PC 打印）

秒杀/拼团/限时折扣
  ├─ 需要：基础商品已建（product）
  ├─ 需要：库存策略明确（秒杀库存隔离）
  └─ 需要：装修位（首页模块）配置露出 → decorate.mobileDecorate

会员等级 / 储值 / 积分
  ├─ 需要：订单流水先有（否则等级数据无意义）
  └─ 储值需要：微信支付已通（充值走充值订单）

发票（增票资质）
  ├─ 需要：财务流程定义（谁审、谁开）
  └─ 可选；首发可关

短信通知
  ├─ 需要：短信服务商账号（阿里云/腾讯云）+ 签名模板审核
  └─ 对应：setting.config/notifySettings（需查具体支持的驱动）

APP (iOS/Android)
  ├─ 需要：开发者账号（苹果 99 刀/年）
  ├─ 需要：Uniapp 打包 + 证书（见 docs）
  └─ v1 跳过；H5 + 小程序已够
```

---

## MVP Recommendation（v1 上线运营的最小功能集）

按"先跑通交易闭环，再逐步放开营销"的顺序。

**Phase A — 可下单（必须全部 OK 才允许上线）：**

1. 商品（含 SKU/库存）+ 分类 + 品牌 → 后台建数据
2. 运费模板 + 默认配送方式
3. 微信支付配置 + 异步回调联通（含退款回调）
4. 用户注册/登录（手机验证码 + 微信授权）
5. 购物车 → 下单 → 支付 → 后台发货 → 用户收货 → 完成
6. 退款流程（用户申请 → 后台审核 → 微信原路退回）
7. 后台账号 + RBAC + 客服外链（企业微信客服）
8. 基础站点设置（店名/Logo/协议/备案号/客服）

**Phase B — 可运营（上线后 1-2 周补齐）：**

9. 移动端 DIY 装修（首页 / 分类栏 / 个人中心）
10. 优惠券 + 满减（productPromotion）
11. 短信 / 邮件 / 微信模板消息 关键节点（下单/发货/签收）
12. 统计面板看懂（销售/访问/会员）
13. 财务对账（对账单导出 + 交易日志）

**Phase C — 增长武器（上线 1 个月后按真实数据决策）：**

14. 秒杀 或 拼团（二选一先跑）
15. 会员等级 + 积分 + 签到
16. 储值（确认微信支付稳定后）
17. 电子面单 + 批量打单

**明确 Defer（不进 v1 backlog，除非运营中冒出强需求）：**

- **APP 打包**：维护成本高，H5 + 小程序已覆盖触达
- **文章/资讯 SEO 站**：单店前期投入产出比低，靠装修页 + 商品 SEO 字段即可
- **商品询价**：实物零售场景不需要
- **企业认证 / 增票资质**：接 B 端客户时再说
- **提现 / 余额大额场景**：合规风险，先不开
- **支付宝/PayPal/YaBandPay/云支付**：微信支付跑通再开
- **小程序直播**：只在真正有直播计划时启用
- **多语言/货币**：国内业务不需要
- **swoole / IS_PRO 协程化**：日订单过千再考虑

---

## 开源版功能地图速查（按 admin 路由分组）

| 路由文件 | 覆盖功能域 | 开源版可用性 |
|---------|-----------|------------|
| `admin.php` | 主账号/店铺绑定 | 可用（单店场景用得少）|
| `authority.php` | 角色/管理员/权限/日志/供应商基础 | 可用；`suppliers` 仅基础档案，不是 S2B2C |
| `common.php` | 缓存/提示/验证码/CSRF | 可用 |
| `content.php` | 文章 + 文章分类 | 可用 |
| `decorate.php` | PC/移动装修、首页模板、分类栏、PC 导航/分类抽屉 | 可用 |
| `finance.php` | 资金面板/发票/交易日志/退款/余额/增票/充值/提现/对账 | 可用；`userWithdrawApply` 建议不开 |
| `login.php` | 后台登录 | 可用 |
| `msg.php` | 管理员消息中心 | 可用 |
| `order.php` | 订单 + 售后 + 订单日志 + 订单配置 | 可用 |
| `panel.php` | 销售/访问/会员统计 | 可用 |
| `print.php` | 打印机 + 打印配置 | 可用 |
| `product.php` | 品牌/分类/评论/商品/SKU/分组/属性/库存日志/批量/服务/电子卡券/询价 | 可用 |
| `promotion.php` | 优惠券/积分兑换/满减/赠品/限时折扣/充值/秒杀/拼团/签到/小程序直播 | 可用 |
| `setting.php` | App 版本/授权/全面 config/友情链接/相册/视频/物流/邮件模板/消息模板/地区/运费/配送/内置相册/区号 | 可用；`crons` 段被注释 = 未启用 |
| `sys.php` | 访问日志 | 可用 |
| `user.php` | 留言/会员/站内信/积分日志/会员等级/企业认证 | 可用 |

---

## Sources

- 本仓库代码实证：`/php/app/adminapi/route/*.php`、`/php/app/api/route/*.php`、`/php/composer.json`、`/php/config/app.php`、`/php/app/model/`
- 官方功能清单：`/README.md`（B2C 单商户段）
- 离线开发文档镜像：`/docs/www.tigshop.com/course/tigshopkf/index.html`（目录结构、PC/Uniapp/Admin/Java/PHP 各端开发文档，非功能列表）
- 项目约束：`/.planning/PROJECT.md`、`/.planning/codebase/ARCHITECTURE.md`

**Confidence 汇总：**
- 开源版功能清单（路由实证）：HIGH
- Pro 功能边界（路由缺失 + README 营销话术）：HIGH
- 各功能的实际稳定性/边界条件：MEDIUM（需部署后实测，特别是秒杀并发、电子面单、微信直播）
