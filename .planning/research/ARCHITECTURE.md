# Architecture Patterns — Tigshop 生产部署架构（单机国内云服务器）

**Domain:** Tigshop PHP 版（ThinkPHP 8）单商户商城的单机生产部署
**Researched:** 2026-09-19
**Overall confidence:** HIGH（核心结论来自官方部署文档原文 + 本仓库配置/路由代码核实）

---

## Recommended Architecture

### 总体拓扑（单机 All-in-One）

```text
                         Internet
                            │ 443 (HTTPS, 已备案域名)
                            ▼
                    ┌───────────────┐
                    │     Nginx     │  唯一入口：TLS 终止 + 静态资源 + 反向代理
                    └──┬───┬───┬───┬┘
           静态         │   │   │   └──────────────┐
      ┌─────────────────┘   │   │                  │ FastCGI
      ▼                     ▼   ▼                  ▼
┌───────────┐  ┌─────────────────────┐   ┌──────────────────┐
│ public/pc │  │ public/admin        │   │  PHP-FPM (8.2)   │
│ (Nuxt3 预 │  │ public/mobile (H5)  │   │  public/index.php│
│  构建静态) │  │ public/storage      │   │  ThinkPHP 多应用 │
└───────────┘  └─────────────────────┘   └──┬───────┬───────┘
                                            │       │
                              ┌─────────────┘       └──────────────┐
                              ▼                                    ▼
                        ┌──────────┐                        ┌────────────┐
                        │ MySQL 8  │                        │  Redis 5+  │
                        │ (主数据) │                        │ 缓存+队列  │
                        └──────────┘                        └─────┬──────┘
                                                                  │ 消费
                              ┌───────────────────────────────────┘
                              ▼
                    ┌───────────────────┐     ┌────────────────────┐
                    │ Supervisor 守护:  │     │ 构建机（本地/CI）: │
                    │ php think         │     │ Node >= 18/19      │
                    │   queue:listen    │     │ 产出静态包上传覆盖 │
                    └───────────────────┘     └────────────────────┘

  微信侧回调入口：微信支付/退款异步通知 → HTTPS POST → Nginx → /api/order/pay/notify
  微信小程序：不占用服务器资源，微信客户端直连 API 域名（需在小程序后台配置 request 合法域名）
```

**关键结论：开源单商户版用 PHP-FPM，不需要 Swoole。** 官方 Nginx 伪静态中 Swoole 反代段（`proxy_pass http://127.0.0.1:99`）明确标注"PRO 版专供"；代码中 `tig_batch_task()` 也仅在 Swoole 扩展加载且 `IS_PRO=1` 时启用协程。技术栈页列 swoole5 为扩展要求，但对免费版部署属于"可装可不装"（装了不影响 FPM 模式）。

### Component Boundaries（部署期组件边界）

| Component | Responsibility | Communicates With | 部署形态 |
|-----------|---------------|-------------------|---------|
| Nginx | TLS 终止、静态资源服务、URL 重写分发、限流/访问控制 | 客户端、PHP-FPM（unix sock 或 127.0.0.1:9000） | systemd 服务 |
| PHP-FPM | 运行 ThinkPHP（adminapi + api 双应用） | MySQL、Redis、微信支付/小程序 API（出站） | systemd / 宝塔管理 |
| MySQL 8 | 主数据库（utf8mb4） | 仅 PHP（bind 127.0.0.1） | systemd 服务 |
| Redis | 缓存 + think-queue 队列存储（默认 db 见 `.env` REDIS_SELECT） | 仅 PHP（bind 127.0.0.1） | systemd 服务 |
| 队列 Worker | `php think queue:listen` 消费 Redis 队列：短信、邮件、超时订单、微信消息推送（`app/job/`: SmsJob/EmailJob/MessageJob/WechatJob/MiniProgramJob/order/*） | Redis、MySQL、微信 API（出站） | **Supervisor 守护（必须，官方明确）** |
| 静态前端 ×3 | pc（Nuxt3 预构建）、admin（Vite SPA）、mobile（Uniapp H5） | 浏览器端直连 API（同域） | 纯文件，Nginx 直出 |
| 构建机 | Node >= 18 执行 vite/uniapp 构建 | 产出 dist 上传服务器 | 不在服务器上（本地或 CI） |
| 微信回调 | 支付/退款异步通知入口 | 微信支付服务器 → Nginx → PHP | 公网可达、无鉴权白名单 |

### URL / 站点布局（单域名方案 — 推荐）

官方 demo（demo.tigshop.cn）即单域名布局，与仓库 `public/` 目录天然对应。**建议单域名 + 路径分流**，理由：一张证书、一次备案、小程序合法域名只需配一个、前端 `VITE_API_URL` 可留空自动取同域。

| URL 路径 | 指向 | 说明 |
|---------|------|------|
| `/` | `public/pc/` 静态（Nuxt3 generate 产物） | PC 前台，仓库已带预构建产物（含 `_nuxt/`、`200.html`、`404.html`） |
| `/admin` | `public/admin/` SPA | 管理后台，`try_files ... /admin/index.html` |
| `/mobile` | `public/mobile/` H5 | Uniapp `build:h5` 产物上传至此 |
| `/api/*` `/adminapi/*` | PHP-FPM → `index.php` | 前后台 REST API（`config/app.php` 的 `app_map`：`pc/h5/mobile/app` 前缀也映射到 api 应用） |
| `/api/order/pay/notify` | PHP（POST，无鉴权） | **微信支付异步回调**，商户平台/代码侧配置的 notify_url 必须指向它 |
| `/api/order/pay/refundNotify` | PHP（POST，无鉴权） | 微信退款异步回调 |
| `/storage` | `public/storage` | 用户上传文件（filesystem `public` disk） |
| `/install` | 安装向导 | **安装完成后必须删除或 Nginx 层封禁**（CONCERNS.md 已列风险） |

可选变体：后台绑定二级域名（官方文档支持：Admin 构建时 `VITE_BASE_DIR` 置空 + 单独站点根目录 + `try_files $uri /$uri /index.html`）。v1 不建议，增加证书与配置复杂度，安全收益可用"改后台路径名"（`VITE_BASE_DIR=admin_xxx`）替代。

**Nginx 伪静态（官方原文，宝塔文档版，FPM 模式）：**

```nginx
# 前端PC端配置
location / {
  try_files $uri /pc/$uri /pc/index.html;
}
# 前端管理后台配置
location /admin {
  try_files $uri $uri/ /admin/index.html;
}
# 前端Mobile配置
location /mobile {
  try_files $uri $uri/ /mobile/index.html;
}
# API 走 PHP-FPM（开源版用这个，与 swoole 方式二选一）
location ~ ^/(api|adminapi|im) {
  if (!-e $request_filename) {
    rewrite ^(.*)$ /index.php?s=$1 last; break;
  }
}
# 移动端静态资源
location /static {
  try_files $uri $uri/ /static/index.html;
}
location ~ .*\.txt$ {
  try_files $uri $uri/ /index.html;
}
```

注意官方提示：**必须去掉宝塔/默认配置里把 js/css/图片转发给 PHP 或特殊处理的规则**，否则 PC 端资源 404、页面空白。

### Data Flow（含微信回调方向）

**浏览/下单（PC/H5/小程序）：**
浏览器/微信客户端 → HTTPS → Nginx → 静态页（pc/mobile）或 PHP API（`/api/...`）→ JWT 中间件 → Service → MySQL/Redis → JSON 响应。

**微信支付闭环（异步回调方向最易被忽视）：**
1. 客户端调 `/api/order/pay/create` → 后端用 easywechat 6.7 向微信支付下单（**出站** HTTPS 到 api.mch.weixin.qq.com）→ 返回前端调起支付参数。
2. 用户支付后，**微信服务器主动 POST** 到 `https://域名/api/order/pay/notify`（**入站**，路由见 `php/app/api/route/order.php:39`，控制器 `app/api/controller/order/Pay.php::notify()`）。
3. 退款同理：`POST /api/order/pay/refundNotify`（route/order.php:41 → `Pay.php::refundNotify()`）。
4. 回调处理完后订单后续动作（发短信、通知等）→ `TigQueue` 入队 Redis → Supervisor 守护的 `queue:listen` 消费 `app/job/`。

**运维含义：** 回调 URL 必须公网 HTTPS 可达且**不能被 JWT/登录中间件拦截**（现状路由未挂 CheckLogin，正确）；HTTPS 证书、域名备案必须先于支付联调完成；服务器出站需放行 443 到微信支付/微信 API。

**队列是硬依赖：** 官方明确 `php think queue:listen` 影响"短信发送、超时订单自动取消"等核心功能，不配 Supervisor 守护 = 订单超时取消失效。

---

## 各前端 Build & Release 流程

| 前端 | 源码位置 | 构建命令 | 产物 | 发布方式 |
|------|---------|---------|------|---------|
| Admin SPA | `view/Tigshop-Admin/` | `npm run build`（`.env.production` 配 `VITE_BASE_URL`/`VITE_BASE_DIR`） | `admin-dist/` | 上传覆盖到 `public/admin/` |
| H5 | `view/Tigshop-Uniapp/` | `npm run build:h5`（`VITE_API_URL` 可留空取同域） | `dist/build/h5/` | 上传覆盖到 `public/mobile/` |
| PC 前台 | **源码不在本仓库** | 官方：`npm run generate`（CSR/静态）→ `.output/public`；`npm run build`（SSR）→ `.output`（含 Nitro server） | 静态目录 | **v1 直接用仓库已提交的 `public/pc/` 预构建产物（CSR 静态形态，含 200.html/404.html），无需 Node 运行时** |
| 微信小程序 | `view/Tigshop-Uniapp/` | `npm run build:mp-weixin`（`manifest.json` 配 appid；`VITE_API_URL` 必填） | `dist/build/mp-weixin/` | 微信开发者工具导入 → 上传 → 公众平台提审发布；**服务器零改动** |

**PC 前台的两种形态要在部署阶段定死：**
- **CSR/静态（当前仓库形态）**：纯静态文件，Nginx `try_files` 直出，无 Node 进程。v1 选这个。
- **SSR（需另行获取 Nuxt3 源码）**：`.output` 部署到独立目录（官方示例 `/web/`），需常驻 Node/Nitro 进程（PM2/Supervisor）+ Nginx 反代，重启进程才生效。涉及源码获取，部署阶段再评估，v1 排除。

### Suggested Build Order（部署顺序与依赖）

```text
1. 服务器运行环境（Nginx + PHP 8.2 + 扩展 fileinfo/redis + MySQL 8 + Redis + Supervisor）
   └─ 后续一切的运行时前提
2. 代码部署 + composer install（vendor 已随仓库提交可跳过，但建议校验）+ runtime/ 可写权限
3. .env 配置（DB/REDIS/JWT_SECRET 重生成/APP_DEBUG=false）→ 安装向导或手动导入 SQL
   └─ 依赖 1、2；产出可用 API
4. Nginx 站点 + 伪静态 + HTTPS 证书（强制 HTTPS）
   └─ 依赖 3（API 可验证）；微信回调前提
5. Supervisor 守护 queue:listen
   └─ 依赖 2、3；订单超时/消息能力生效
6. 管理后台上线（先用仓库 public/admin 预构建，或本地 npm run build 覆盖）
   └─ 依赖 4；运营可用
7. H5 构建发布到 public/mobile
   └─ 依赖 4；与 6 可并行
8. 微信支付商户号配置（商户后台 notify_url + 后台支付参数）→ 真实支付/退款联调
   └─ 依赖 4（HTTPS）、5（队列）；核心闭环
9. 小程序 build:mp-weixin → 开发者工具上传 → 提审发布
   └─ 依赖 8（支付在小程序端验证）；审核有周期，最后启动
10. 安全加固收尾：删除/封禁 /install、CORS 白名单收紧、默认口令修改
    └─ 贯穿全程，上线前必查
```

**依赖要点：**
- 前端三端（admin/H5/pc）之间无构建依赖，可并行；都依赖 API 已在线（4）。
- 微信支付联调（8）依赖 HTTPS（4）和队列（5）——没队列，支付成功后的异步动作会丢。
- 小程序（9）不阻塞网站上线，但审核周期不可控，宜早提审。
- 构建均在本地/CI 完成，**服务器不需要 Node**（除非未来切 PC SSR）。

---

## Patterns to Follow

### Pattern 1: 单机分层 + Supervisor 守护队列
**What:** Web（Nginx+FPM）/ 数据（MySQL/Redis 绑 localhost）/ 后台进程（Supervisor 管 `queue:listen`）三层同机。
**When:** v1 单商户、预期中小流量，官方标准形态。
**Example:** Supervisor 配置：运行目录 `/www/wwwroot/项目根目录/php`，启动命令 `php think queue:listen`（注意运行目录是 `php/` 而非仓库根，`think` 在 `php/` 下）。

### Pattern 2: 构建与运行分离
**What:** Node 只在构建机；服务器只有 PHP/Nginx/MySQL/Redis。前端发版 = 本机构建 → rsync/上传覆盖 `public/{admin,mobile,pc}`。
**When:** 三个前端全部为静态产物的 v1 形态。
**Instead of:** 在服务器上装 Node 跑构建（浪费内存、扩大攻击面）。

### Pattern 3: 环境差异全部收敛到 `.env` / `.env.production`
**What:** PHP 侧 `.env`（DB/REDIS/JWT/APP_DEBUG，模板 `php/.example.env`）；前端侧 `.env.production`（VITE_API_URL 同域可留空）。
**Example（`php/.env` 关键项）:**
```ini
[APP] DEBUG = false
[JWT] SECRET = <重新生成，替换仓库默认硬编码值>
[DB] HOST=127.0.0.1 NAME=tigshop USER=... PASS=...
[REDIS] HOST=127.0.0.1 PASSWORD=<设置>
[QUEUE] DEFAULT=redis
```

## Anti-Patterns to Avoid

### Anti-Pattern 1: 保留 /install 可访问
**What:** 安装向导部署后不删不禁。
**Why bad:** CONCERNS.md 已列：安装脚本可被重放重置系统（含 SQL 注入风险面）。
**Instead:** 安装完成后删除 `public/install/` 或 Nginx `location /install { deny all; }`。

### Anti-Pattern 2: 忘记队列守护进程
**What:** 只起 FPM，不配 `queue:listen`。
**Why bad:** 超时订单不取消、短信/微信通知不发——功能静默失效，表面看不出来。
**Instead:** Supervisor 必备条目 + 进程数告警。

### Anti-Pattern 3: 为免费版引入 Swoole/SSR 运行时
**What:** 照搬文档装 swoole 反代 99 端口，或为 PC 起 Nitro 进程。
**Why bad:** 官方标注该段配置为"PRO 版专供"；免费版无 IM 需求，徒增进程管理与排错面。
**Instead:** FPM + 静态 pc 产物；确需 SSR 时再单独里程碑。

### Anti-Pattern 4: 小程序/H5 混用域名
**What:** 小程序 request 合法域名配 A 域，H5 从 B 域调 API。
**Why bad:** 小程序合法域名白名单有限且必须 HTTPS+备案；CORS 目前 `*` 全开是 CONCERNS.md 已知风险，域名收敛后才能收紧白名单。
**Instead:** 单域名承载 API，小程序后台、H5、PC 全部指向它。

## Scalability Considerations

| Concern | v1（日单 < 100） | 增长期（日单 1K 级） | 更大规模 |
|---------|------------------|---------------------|----------|
| PHP 运行时 | FPM + OPcache（官方推荐） | FPM 调 worker 数；或评估 Swoole 模式 | 多机 + LB |
| 队列 | 单 `queue:listen` | 多 worker / 按队列拆分 | 独立队列机 |
| 文件存储 | 本地 `public/storage` + 定期备份 | 迁 OSS/COS（composer 已内置 SDK，`config/filesystem.php` 可扩展） | CDN + 对象存储 |
| MySQL | 单机 + 每日备份 | 云 RDS / 只读实例 | 分库分表不在本阶段考虑 |
| Redis | 单机无密码仅本机 | 加密码 + 持久化策略 | 云 Redis |
| PC 前台 | 静态 CSR 产物 | 迁 OSS + CDN 全站加速 | SSR（需源码） |

## Sources

- 官方宝塔部署文档（Nginx 伪静态原文、Supervisor、环境要求）— https://www.tigshop.com/course/tigshop-php/7967185949630559264 [HIGH]
- 官方技术栈/环境要求（PHP>=8.2、MySQL>=8、扩展 fileinfo/redis/swoole5、Node>=18、Supervisor）— https://www.tigshop.com/course/tigshop-php/227260428699149653 [HIGH]
- 离线开发文档镜像（本仓库 `docs/www.tigshop.com/course/tigshopkf/`）：PC CSR 发布 `287213677012607184.html`、PC SSR 发布 `877363996159603211.html`、H5 发布 `727213674782344133.html`、小程序发布 `697213674960479379.html`、Admin 配置和发布 `277213672739792148.html`、后台换地址/绑二级域名 `167237059006994137.html` [HIGH — 本仓库原文]
- 本仓库代码核实：`php/config/app.php`（app_map 路径映射）、`php/config/queue.php`（Redis 队列）、`php/config/filesystem.php`（public/storage）、`php/app/api/route/order.php:39-41`（支付/退款回调路由）、`php/app/api/controller/order/Pay.php:190,226`（notify/refundNotify）、`php/app/job/`（任务清单）、`php/public/`（pc/admin/mobile/install 布局）、`php/.example.env` [HIGH — 代码直读]
- 微信公众平台"服务器域名白名单/HTTPS"要求 — 通用平台规则（MEDIUM，部署阶段以小程序后台实际校验为准）
