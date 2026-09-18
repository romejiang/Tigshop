# Roadmap: FastShop

## Overview

FastShop 是基于 Tigshop 开源版（PHP / ThinkPHP 8）的部署上线项目，v1 不写新业务代码。路线图沿"环境基线 → 部署初始化 → 安全加固 → 支付闭环 → 商城上线 → 小程序提审 → 运营就绪"的路径推进：先把服务器与仓库卫生打牢，再完成安装与 HTTPS，随后关闭全部 go-live 级安全隐患并跑通微信支付真实交易，最后发布 PC/H5/小程序三端并以备份、监控、通知收口进入可运营状态。

## Phases

**Phase Numbering:**
- Integer phases (1, 2, 3): Planned milestone work
- Decimal phases (2.1, 2.2): Urgent insertions (marked with INSERTED)

Decimal phases appear between their surrounding integers in numeric order.

- [ ] **Phase 1: 服务器环境基线与仓库卫生** - 国内云服务器 LEMP 栈就绪，vendor/ 与生产配置移出 git 跟踪
- [ ] **Phase 2: Tigshop 部署、HTTPS 与安装初始化** - 代码上线、安装向导完成、全站强制 HTTPS、安装目录即时清除
- [ ] **Phase 3: 队列守护、管理后台与安全加固** - 队列 worker 常驻，关闭 JWT 硬编码/CORS 全开放/默认凭据等 go-live 级隐患
- [ ] **Phase 4: 微信支付对接与交易闭环** - 商户号配置、回调公网可达、0.01 元真实支付 + 退款全链路演练
- [ ] **Phase 5: PC/H5 商城上线与运营数据初始化** - 双端发布、商品与物流数据就绪、对象存储 + CDN 启用
- [ ] **Phase 6: 微信小程序提审与发布** - 小程序构建、授权登录、类目审核通过并发布
- [ ] **Phase 7: 运营就绪与上线闸门** - 备份演练、监控告警、消息通知、go-live checklist 收口

## Phase Details

### Phase 1: 服务器环境基线与仓库卫生
**Goal**: 服务器具备运行 Tigshop 的全部运行时前提，仓库卫生问题在首次部署前清除
**Mode:** mvp
**Depends on**: Nothing (first phase)
**Requirements**: ENV-01, ENV-05
**Success Criteria** (what must be TRUE):
  1. Nginx、PHP 8.3 FPM、MySQL 8.0、Redis 7.2 在服务器上运行且开机自启，PHP 扩展满足安装向导硬性检测
  2. 防火墙仅放行 22/80/443，MySQL 与 Redis 仅监听 127.0.0.1，Redis 已设 requirepass 且淘汰策略为 noeviction
  3. git 跟踪中不再包含 `vendor/` 与 `.env.production`，`composer.json` 依赖已钉版（topthink/framework=8.0.3）
**Plans**: TBD

### Phase 2: Tigshop 部署、HTTPS 与安装初始化
**Goal**: Tigshop 在服务器上完成安装初始化，域名 + 强制 HTTPS 生效，安装残留即时清除
**Mode:** mvp
**Depends on**: Phase 1
**Requirements**: ENV-02, ENV-03, SEC-01, SEC-06
**Success Criteria** (what must be TRUE):
  1. 浏览器访问 `https://域名` 可打开商城响应，HTTP 全站 301 跳转 HTTPS，证书有效
  2. 安装向导执行完成，数据库导入成功，`install.lock` 已生成
  3. `public/install/` 已删除且 Nginx 层 deny，直接访问安装路径返回 404/403
  4. 生产 `.env` 权限 0600、`APP_DEBUG=false`、所有密钥随机生成
**Plans**: TBD
**Research flag**: 规划时需实测 Tigshop cron 调度机制（读 `CronsService.php`）；验证 `php/public/pc/` 是纯静态 CSR 还是含 SSR server 入口

### Phase 3: 队列守护、管理后台与安全加固
**Goal**: 队列 worker 常驻不失效，管理后台可安全登录，全部 go-live 级代码/配置安全隐患关闭
**Mode:** mvp
**Depends on**: Phase 2
**Requirements**: ENV-04, TRADE-06, SEC-02, SEC-03, SEC-04, SEC-05, ADMIN-01, ADMIN-05
**Success Criteria** (what must be TRUE):
  1. systemd 守护的 `queue:listen` worker 常驻运行，超时未支付订单被自动取消（可观察订单状态流转）
  2. 管理员可通过自定义后台路径（非默认 `/admin`）登录，RBAC 权限校验生效，默认管理员密码已更换
  3. JWT 密钥从环境变量读取，代码库中不存在硬编码密钥与兜底/默认凭据逻辑
  4. 跨域请求仅白名单域名放行；`/adminapi/common/tool/creat` 等敏感接口在 Nginx 层返回 404
**Plans**: TBD

### Phase 4: 微信支付对接与交易闭环
**Goal**: 微信支付商户号完成对接，支付/退款异步回调联通，真实资金全链路验证通过
**Mode:** mvp
**Depends on**: Phase 3
**Requirements**: TRADE-02, TRADE-03, TRADE-04, TRADE-05, TRADE-07
**Success Criteria** (what must be TRUE):
  1. 用户下单后可调起微信支付完成付款，异步回调正确更新订单状态（easywechat 6.7 配置完成）
  2. `/api/order/pay/notify` 与 `/api/order/pay/refundNotify` 公网 HTTPS 可达且不被 JWT 拦截
  3. 用户可申请退款/售后，商家后台可处理并原路退款
  4. 0.01 元真实支付 + 主动退款全链路演练通过，资金正确退回
**Plans**: TBD
**Research flag**: 微信支付"公钥模式 vs 平台证书模式"需结合最新微信支付文档实测后二选一全套一致（规划阶段做 deeper research）

### Phase 5: PC/H5 商城上线与运营数据初始化
**Goal**: PC 与 H5 商城对用户开放完整购物闭环，商品/物流/站点数据初始化完成，图片走对象存储 + CDN
**Mode:** mvp
**Depends on**: Phase 4
**Requirements**: TRADE-01, USER-01, USER-03, USER-04, SHIP-01, SHIP-02, SHIP-03, ADMIN-02, ADMIN-03, ADMIN-04, WEB-01, WEB-02, WEB-03, OPS-01
**Success Criteria** (what must be TRUE):
  1. 用户在 PC（Nginx 直出预构建产物）和 H5（`build:h5` 产物）上可浏览商品（分类/搜索/详情）、手机号验证码注册登录、加购下单
  2. 用户可管理收货地址、查看订单历史与物流信息
  3. 商家在后台完成商品/分类/品牌/SKU/库存初始化，订单管理（发货/退款处理/导出）可用，运费模板与物流公司配置完成、发货可填运单号
  4. 移动端首页 DIY 装修基础配置完成，站点名称/Logo/客服/用户协议/备案号展示正确
  5. 商品图片经对象存储（OSS/COS）+ CDN 分发，不落本地磁盘
**Plans**: TBD
**UI hint**: yes

### Phase 6: 微信小程序提审与发布
**Goal**: 微信小程序通过审核并发布，用户可在小程序内完成授权登录与购物
**Mode:** mvp
**Depends on**: Phase 5
**Requirements**: USER-02, WEB-04, WEB-05
**Success Criteria** (what must be TRUE):
  1. 用户可在微信小程序内授权登录并浏览商品、下单支付
  2. 小程序以"商家自营 > 实物电商"类目提审通过并发布（无"入驻/招商/开店/商户"字样）
  3. 小程序合法域名（API 域名 + OSS/CDN 域名）配置完成，真机预览全流程可用
**Plans**: TBD
**UI hint**: yes
**Research flag**: 微信小程序类目规则与审核政策持续演进，提审前需查最新官方文档（建议规划时 `--research-phase`）

### Phase 7: 运营就绪与上线闸门
**Goal**: 备份、监控、通知全部就位，go-live checklist 全量通过，商城进入可运营状态
**Mode:** mvp
**Depends on**: Phase 6
**Requirements**: OPS-02, OPS-03, OPS-04
**Success Criteria** (what must be TRUE):
  1. 备份策略就位（代码/数据库/`.env`/上传文件/证书）并成功演练过一次恢复
  2. 监控告警生效（云监控 + 队列积压监控），logrotate 配置完成
  3. 用户下单/发货/签收时可收到微信模板消息或邮件通知
  4. Go-live checklist 全量过一遍，端到端真实交易最终验证通过
**Plans**: TBD

## Progress

**Execution Order:**
Phases execute in numeric order: 1 → 2 → 3 → 4 → 5 → 6 → 7
（Phase 5 与 Phase 6 在资源允许时可并行；小程序审核周期不可控，Phase 6 构建完成后可先行提审。）

| Phase | Plans Complete | Status | Completed |
|-------|----------------|--------|-----------|
| 1. 服务器环境基线与仓库卫生 | 0/? | Not started | - |
| 2. Tigshop 部署、HTTPS 与安装初始化 | 0/? | Not started | - |
| 3. 队列守护、管理后台与安全加固 | 0/? | Not started | - |
| 4. 微信支付对接与交易闭环 | 0/? | Not started | - |
| 5. PC/H5 商城上线与运营数据初始化 | 0/? | Not started | - |
| 6. 微信小程序提审与发布 | 0/? | Not started | - |
| 7. 运营就绪与上线闸门 | 0/? | Not started | - |
