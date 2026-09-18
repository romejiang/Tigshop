# Pitfalls Research

**Domain:** Tigshop (PHP / ThinkPHP 8 + Uniapp) 自运营实物电商 — 生产部署与运营
**Researched:** 2026-09-19
**Confidence:** HIGH（基于 Tigshop 官方"部署失败常见问题/Swoole/小程序部署/图片上传/短信"五篇 FAQ、官方论坛真实故障帖、微信支付商户文档、微信小程序类目审核规则、以及本仓库 CONCERNS.md 已识别的代码级风险交叉印证）

> 项目语境：`PROJECT.md` 明确"先部署上线、真实交易闭环"，v1 里程碑只做"部署 + 微信支付 + 小程序 + 加固"。本文档只收录**会让这次上线翻车、返工、或被微信拒审**的具体坑，按"安装/环境 → 代码级遗留风险 → 微信生态 → 运营期"分组，每条标注应当落在哪个阶段处理。

---

## Critical Pitfalls — 会直接导致上线失败 / 资金风险 / 被微信拒审

### Pitfall 1: 把 `public/install/` 留在生产环境

**What goes wrong:**
Tigshop 的 Web 安装向导 `php/public/install/index.php` 在 step=3 直接用用户提交的 `dbname`/`account` 拼 SQL（CONCERNS.md 已确认行号 437/449/455），并把 `.env` 写成 0777。一旦生产环境还保留这个入口，任何人都能重跑安装、改掉数据库连接、或借助拼接 SQL 打穿库。Tigshop 论坛"页面安装获取配接口失败"一帖（post/337611173584265838）里，安装流程跑完后 `.env` 和 `install.lock` 都**没**写成功——反过来也意味着这个目录的写权限/锁机制在不同面板下不可靠。

**Why it happens:**
安装向导跑通后没有强制删除/锁定机制；运维跟着宝塔教程走完站点就上线，忘了这一步。

**How to avoid:**
- 安装完成后立刻 `rm -rf php/public/install/`，或者用 Nginx 规则 `location ^~ /install { return 404; }`。
- `.env` 改为 `0640 www:www`。
- 把这一步写进部署 Runbook，不要靠记忆。

**Warning signs:**
`curl -I https://your-domain/install/index.php` 返回 200；`ls -l php/.env` 权限是 `-rwxrwxrwx`。

**Phase to address:** 部署阶段（上线前必须完成的 hardening 项）。

---

### Pitfall 2: 硬编码 JWT 密钥 + 默认管理员密码上线

**What goes wrong:**
`php/app/service/admin/authority/AccessTokenService.php` 第 25/73/92 行硬编码 JWT 签名 key；`AdminAccountService.php:242` 兜底写入 `password_hash('admin123321', ...)`；`.example.env` 里 `SECRET=342b229ae8aae1f6559b98eec9d75319` 是**仓库里公开的固定值**。任何 clone 过 Tigshop 的人都能伪造 admin token（Redis 缓存校验可被"自带新 UUID 的伪造 token"绕过，见 CONCERNS.md）。配合默认 admin/admin123 或 admin123321，就是白送的后台。

**Why it happens:**
Tigshop 把 JWT key 写死在类属性里，没有读 `env()`；安装向导不会强制改密码。

**How to avoid:**
- 部署前把 `AccessTokenService` 的 key 改为 `env('JWT_SECRET')`，并在 `.env` 生成随机 64 字节串。
- 首次登录后台立刻改 admin 密码；删除/禁用兜底创建逻辑。
- 轮换 `.env` 里的 `SECRET` 为随机值，不用 example 里的。

**Warning signs:**
`grep -rn "admin123321\|342b229ae8aae1f6559b98eec9d75319" php/` 还有命中；线上能用 demo 密码登录。

**Phase to address:** 部署阶段的"上线前安全加固"——这是 `PROJECT.md` Active 列表里已声明的一项。

---

### Pitfall 3: CORS `*` + `Allow-Credentials: true` 同时开着

**What goes wrong:**
`php/app/middleware/AllowCrossDomain.php:26/45` 目前对所有 origin 返回 `Access-Control-Allow-Origin: *` 且允许 credentials。任何恶意站点都能带着用户 cookie 调 admin/api 接口。这是教科书级 CSRF 漏洞。

**Why it happens:**
代码里能看到被注释掉的 allow-list 逻辑——上游留了个"先放行调试"的默认，二开的人常常忘了收紧。

**How to avoid:**
- 恢复 origin allow-list，只允许自家域名（PC/H5/admin）。
- 永远不要在 `Allow-Credentials: true` 的响应里配 `*`。
- 上线前用 `curl -H "Origin: https://evil.example" -H "Cookie: ..." https://api.xxx/adminapi/...` 自测一次。

**Warning signs:**
响应头同时出现 `Access-Control-Allow-Origin: *` 和 `Access-Control-Allow-Credentials: true`。

**Phase to address:** 部署阶段安全加固。

---

### Pitfall 4: 微信小程序类目选错 → 审核被拒 / 要求 EDI

**What goes wrong:**
小程序"电商平台"类目（多商家入驻模式）要求《增值电信业务经营许可证》B21 EDI 证，且需内资企业、注册资本 ≥100 万、3 名员工社保、域名备案一致。但本项目是**自营**单商家（`PROJECT.md` 明确 B2B2C 多商户为 Out of Scope）。如果误选"电商平台"或代码里出现"商家入驻/招商"字样，审核就会被驳回要 EDI——而你没有。

**Why it happens:**
开源商城后台普遍带"商家入驻/招商加盟"菜单；新手提审时忽略了描述、首页装修、或隐藏路由里残留的多商户字眼，被微信审核识别为平台模式。

**How to avoid:**
- 服务类目选"商家自营 > 实物电商"对应类目（不选"电商平台"）。
- 提审前在前端/装修/简介里清理所有"入驻、招商、开店、商户"字样。
- 后台把多商户/分销相关菜单关闭。
- 提审资料中明确"自营、无第三方入驻"。

**Warning signs:**
提审被拒理由出现"类目不符/涉及平台经营/需提供 EDI"；后台装修或底部导航出现"商家入驻"链接。

**Phase to address:** 微信小程序构建与提审阶段。

---

### Pitfall 5: 微信支付"平台证书模式 vs 公钥模式"选错导致回调验签失败

**What goes wrong:**
微信商户平台 2024 年起逐步推"微信支付公钥"模式替代老的"平台证书自动下载"模式。SDK 后台切换模式后会出现：
- 报错 `无可用的平台证书，请在商户平台-API安全申请使用微信支付公钥`
- 报错 `Illegal base64 character 2d` — 把 `apiclient_cert.pem`（商户证书）当成 `pub_key.pem`（平台公钥）传给 SDK
- 报错 `商户未设置加密的密钥` — APIv3 密钥没设置或不匹配

Tigshop 论坛已有真实故障帖 `post/617468846842115153`："微信支付无法配置平台证书 / 公钥 ID 填不进去"。

**Why it happens:**
easywechat 6.7 支持两种模式，但商户平台 UI 上两种配置入口并存；`runtime/certs/wechat/` 里要放的文件名不一样；退款/回调对证书的需求和支付不同。

**How to avoid:**
- 决定走"公钥模式"或"平台证书模式"之一，全套一致；不要混。
- 公钥模式必需：商户号 mchid、`apiclient_key.pem`（商户私钥）、`pub_key.pem`（微信支付公钥，不是 apiclient_cert）、`public_key_id`、APIv3 密钥。
- 证书模式必需：商户号、`apiclient_key.pem`、`apiclient_cert.pem`、APIv3 密钥、由 SDK 自动下载平台证书。
- 把 `runtime/certs/wechat/` 目录权限设为运行用户可写、Web 不可访问。
- 上线前用一笔 0.01 元真实支付 + 主动退款，把"下单 → 回调 → 退款 → 退款回调"全链路跑一遍。

**Warning signs:**
回调日志里出现验签失败；后台"支付配置"保存后提示证书/公钥 ID 校验失败；退款接口报 400。

**Phase to address:** 微信支付对接阶段。

---

### Pitfall 6: request 合法域名 / 业务域名没配全 → 小程序白屏或接口 400

**What goes wrong:**
微信小程序后台要求配置 `request 合法域名 / socket / uploadFile / downloadFile`。Tigshop 小程序运行时除了主 API 域名，还可能请求 OSS/COS 图片域名、IM WebSocket（多商户）、客服域名。漏配任何一个都会在真机报 `url not in domain list`；开发工具里因为勾选了"不校验合法域名"根本看不出来。

**Why it happens:**
开发工具默认跳过域名校验，部署到体验版/正式版才暴露；Tigshop 的存储 URL 是后台"存储设置"动态下发的，改了存储就改了 downloadFile 域名。

**How to avoid:**
- 在 mp 后台把 API 域名 + 存储域名 + WebSocket 域名 + 客服域名一次配齐。
- 真机预览必测；不要只在开发工具里测。
- 切换 OSS/CDN 域名时同步更新合法域名。

**Warning signs:**
开发工具一切正常，真机预览图片不显示 / 接口报 `domain list` 错误。

**Phase to address:** 微信小程序构建阶段（在提审之前就要做）。

---

### Pitfall 7: Swoole 常驻进程不重启 → 代码改了不生效 / 端口冲突

**What goes wrong:**
Tigshop 官方"Swoole 部署常见问题"明确：**swoole 是常驻进程，每次改代码或配置都必须重启 swoole 进程**。常见三类故障：
1. 改了 `.env` 或 PHP 代码但页面行为不变——忘了重启 swoole。
2. 起 swoole 报端口占用——之前进程没杀干净，或端口被别的服务占用（官方建议先 `netstat -tln | grep <port>` 确认）。
3. Nginx 伪静态同时配了 FPM 和 swoole 转发到 `/(api|adminapi|im)`，请求随机走两条路径，出现"有时新代码有时旧代码"的灵异现象。

**Why it happens:**
传统 PHP-FPM 是每次请求重新加载，运维形成肌肉记忆；切到 swoole 后忘了它的"常驻"语义。

**How to avoid:**
- 二选一：要么 Nginx 转发 PHP-FPM，要么全部转发 `127.0.0.1:99` 给 swoole；**不要并存**。
- 部署脚本里固定 `supervisorctl restart swoole`（或 `php think swoole restart`）。
- 用 Supervisor 守护 swoole 与 `queue:listen` 两个进程，宝塔面板有现成的"进程守护管理器"。

**Warning signs:**
"刚改的代码线上不生效"；`netstat` 看到 swoole 端口被多进程占用；同一接口偶发返回旧数据。

**Phase to address:** 部署阶段（架构选型）+ 后续每次发版。

---

### Pitfall 8: think-queue 守护没起 → 短信不发、未支付订单不自动取消、对账任务不跑

**What goes wrong:**
Tigshop 的短信、未支付订单自动取消、微信退款后续动作都走 `topthink/think-queue` + Redis。官方"短信发送失败常见问题"把"队列进程没配"列为第三条常见原因。如果只起了 Nginx+PHP-FPM，没起 `php think queue:listen`，下单流程能走通但所有异步副作用都丢失。

**Why it happens:**
部署教程里队列被标"可选"；宝塔/Supervisor 配置稍麻烦，新手先跳过，忘了回来补。

**How to avoid:**
- 部署清单里把 Supervisor / 进程守护管理器加一条 `php think queue:listen`，自动拉起、自动重启。
- 监控：每天检查 `runtime/log/` 是否有 Job 执行记录；或者给 `queue:listen` 加个心跳日志。
- 知道 `queue:work --once` 和 `queue:listen` 的区别：调试时用前者，生产用后者。

**Warning signs:**
用户注册/下单后收不到短信；后台订单 30 分钟后仍是"待支付"未自动取消；`redis-cli LLEN queues:*` 持续增长。

**Phase to address:** 部署阶段（必须在首发就配上，不能"先跳过"）。

---

### Pitfall 9: 后台图片/视频上传失败 — `public/` 目录权限 + 云存储配置漂移

**What goes wrong:**
官方"后台图片上传失败"列出三个高频原因：
1. 后台"存储设置"字段不全。
2. 本地存储时 `php/public/` 不可写。
3. OSS/COS 的 AK/SK、bucket、domain 任一项与云控制台不一致。

叠加 CONCERNS.md 提到的"上传无 MIME/扩展名校验"，就算配置对了也可能上传成功但访问被 Web 服务器拦截（`.php` 被执行，或 `.jpg` 被 FPM 解析）。

**Why it happens:**
宝塔建站点默认 owner 是 `root`，PHP-FPM 以 `www` 跑；新建目录没 chown。云存储切换后忘了同步改小程序 downloadFile 合法域名（见 Pitfall 6）。

**How to avoid:**
- `chown -R www:www php/public php/runtime`。
- 上传白名单：扩展名 + MIME 双校验（FileStorage 目前只做了一半）。
- 上传目录通过 Nginx `location ~* /upload/.*\.php$ { deny all; }` 关闭脚本执行。
- 决定用 OSS/COS 就一次切到位，避免本地/OSS 混用导致旧图片 404。

**Warning signs:**
后台上传报 500 但 PHP 错误日志没东西（被 FPM 权限拦）；上传成功但前端访问 403/404。

**Phase to address:** 部署阶段 + 上线前安全加固。

---

### Pitfall 10: 上线时忘删 / 忘改 `Powered by Tigshop` 版权标识 → 违反 Apache-2.0 附加条款

**What goes wrong:**
Tigshop 是 Apache-2.0 但官方 README 明确："Powered by Tigshop 版权标识原则上不能去掉，购买授权或去版权即可后台设置隐藏"。未授权就去掉版权信息是违约，可能被官方追责或失去后续更新/支持资格。授权还区分"1 个根域名+5 子域名"与"5 根域名"企业版，超出范围也算违约。

**Why it happens:**
Apache-2.0 给人的印象是"可以随便改"；二开方为了"看起来是自有品牌"直接去掉了。

**How to avoid:**
- 默认保留"Powered by Tigshop"。
- 想去除：购买官方授权并在后台关闭；保留购买凭证。
- 多域名/集团部署：核对授权允许的范围。

**Warning signs:**
底部/`tig-copyright.vue` 组件被删除但没有授权记录。

**Phase to address:** 上线前合规检查（一次决策，长期生效）。

---

### Pitfall 11: vendor/ 直接 commit 进仓库 + composer.json 用 `@dev` / Gitee fork → 无法审计、无法安全更新

**What goes wrong:**
`php/vendor/` 306MB 已提交进 git；`composer.json` 里 `alipaysdk/openapi: *@dev`、`firebase/php-jwt` 和 `thans/tp-jwt-auth` 走 `gitee.com/tigshop-work/*` fork。意味着：
- 线上到底跑的是哪个版本无从核对（git 里的 vendor 可能与 composer.json 不一致）。
- 上游修安全漏洞时，fork 不一定跟进。
- `*@dev` 每次 `composer update` 都可能拉到一个不同的 commit，构建不可重现。

**Why it happens:**
官方为了让用户"开箱即用"，直接打了个 vendor 压缩包；二开的人就这么用了。

**How to avoid:**
- 仓库 `.gitignore` 排除 `vendor/`；CI/部署机上 `composer install --no-dev --optimize-autoloader`。
- 把 `alipaysdk/openapi` 钉到稳定版本号；评估把 jwt 包切回 Packagist 官方。
- 生产部署前 `composer audit` 跑一遍。

**Warning signs:**
`git status` 里 vendor 目录有 dirty 文件；`composer.lock` 和 vendor 时间戳差很多。

**Phase to address:** 部署阶段（先做仓库卫生，再做构建管线）。

---

### Pitfall 12: `APP_DEBUG` 未显式关闭 → 每条 SQL 都被记进日志 / 错误页泄露堆栈

**What goes wrong:**
`php/config/database.php:56` 写死 `'trigger_sql' => env('APP_DEBUG', true)` ——**缺省 true**。如果 `.env` 里没写 `APP_DEBUG=false`，所有 SQL 都被记录，错误页还会带 ThinkPHP 调试堆栈（路径、SQL、参数全暴露）。`config/swoole.php:50` 同款问题。

**Why it happens:**
ThinkPHP 习惯性 debug 默认开；部署文档没把"显式关闭"写进 checklist。

**How to avoid:**
`.env` 里**必须显式**写 `APP_DEBUG=false`，不依赖缺省。生产错误页自定义成 500.html。

**Warning signs:**
线上接口故意触发一个 SQL 错误，返回体里有完整堆栈；`runtime/log/` 增长异常快。

**Phase to address:** 部署阶段上线前 hardening。

---

## Moderate Pitfalls — 不致命但会拖慢上线或引发客诉

### Pitfall 13: PC 端 Nuxt3 SSR 源码不在本仓库 — 用编译产物就要接受"不可改"

**What goes wrong:** `php/public/pc/` 是 Nuxt3 SSR **编译产物**，源码不在仓库。想改任何 PC 前台样式/结构都做不了；SSR 还依赖一个 Node 进程常驻（部署文档"pc 发布 SSR"：覆盖 `.output` 后要重启 Node 进程）。
**Prevention:** 接受"PC 先用编译产物 + 后台装修"策略（`PROJECT.md` 已定）；或主动联系官方获取 PC 源码。SSR Node 进程也要 Supervisor 守护。
**Phase to address:** PC 商城上线阶段。

### Pitfall 14: 短信签名/模板未通过阿里云审核 — 注册/下单短信静默失败

**What goes wrong:** 阿里云短信要求签名与模板分别审核，且模板 ID 要在 Tigshop 后台"通知设置"里替换。常见三类失败：签名未备案、模板未过审、模板 ID 没换。叠加队列没起（Pitfall 8）就成了"完全收不到短信"。
**Prevention:** 提审小程序前一周就把签名/模板提交阿里云审核；上线前用测试手机号走一遍注册-下单-支付-发货短信链路。
**Phase to address:** 微信支付对接阶段（短信通知与订单通知同步验证）。

### Pitfall 15: `php/package-lock.json`、`view/*/.env.production` 被提交 → 生产密钥外泄

**What goes wrong:** `view/Tigshop-Admin/.env.production`、`view/Tigshop-Uniapp/.env.production` 已提交。如果曾经填过真实 API 域名/密钥，git 历史里就永远存在。
**Prevention:** `git filter-repo` 清历史；`.gitignore` 加规则；CI 在构建时注入 env。
**Phase to address:** 仓库卫生 / 部署管线搭建阶段。

### Pitfall 16: 支付配置数据库存配置、PEM 文件写 `runtime/certs/wechat/` → 迁移/备份时容易漏

**What goes wrong:** CONCERNS.md 已指出 `runtime/certs/wechat/` 由后台"支付配置"写入；服务器迁移、备份恢复如果只备份了代码库 + MySQL，PEM 证书就丢了，支付立刻挂。
**Prevention:** 把 `runtime/certs/` 纳入备份；或者改为放对象存储 / 配置中心；文档化"迁移清单 = 代码 + 数据库 + .env + runtime/certs + public/upload"。
**Phase to address:** 部署阶段运维 Runbook。

### Pitfall 17: 宝塔 Nginx 默认静态转发与 Tigshop 伪静态冲突 → 安装页/PC 资源空白

**What goes wrong:** 官方"安装失败自查"第一条：宝塔 Nginx 自带的 js/css/img 静态转发规则会拦截 Tigshop 的伪静态，导致安装页或 PC 端白屏。
**Prevention:** 按官方部署教程删掉默认静态转发；只保留 `pc/admin/mobile/api/adminapi/im/static` 这几条 location。
**Phase to address:** 部署阶段。

### Pitfall 18: 后台"代码生成器"路由 `/adminapi/common/tool/creat` 未屏蔽

**What goes wrong:** CONCERNS.md 指出 `Tool.php` 可在服务器写 PHP 源文件，只校验 admin JWT 没校验权限。配合 Pitfall 2 的弱 JWT，等于远程代码执行。
**Prevention:** 生产构建移除 `Tool.php` 或在 Nginx 层 `location = /adminapi/common/tool/creat { return 404; }`。
**Phase to address:** 上线前安全加固。

---

## Minor Pitfalls — 知道就绕开

### Pitfall 19: ThinkPHP 8 与 tigshop 依赖版本耦合 — "Too few arguments to function Request::filterData(), 4 passed"

**What goes wrong:** `topthink/framework` 升到非 8.0.3 就会抛这个错。
**Prevention:** `composer.json` 把 `topthink/framework` 钉到 `8.0.3`；不要裸跑 `composer update`。
**Phase:** 依赖管理 / 每次升级。

### Pitfall 20: Node 版本不对导致 admin/Uniapp 构建失败

**What goes wrong:** 官方要求 Node 19+；老服务器 Node 16 直接 `npm install` 报错或产物异常。
**Prevention:** 用 nvm 钉 Node 版本到官方推荐；CI 构建机同样版本。
**Phase:** 前端构建 / 小程序构建。

### Pitfall 21: `php think queue:work --once` 与 `queue:listen` 混用导致任务被消费但日志看不到

**Prevention:** 生产只用 `queue:listen` + Supervisor；调试才用 `work --once`。
**Phase:** 部署 / 运营期。

### Pitfall 22: 默认后台路径 `/admin` 不改 → 被扫描器盯上

**Prevention:** 按官方"更换登录地址/绑定二级域名"教程改 `VITE_BASE_DIR` 重新打包，或绑二级域名。
**Phase:** 上线前 hardening。

### Pitfall 23: 上传文件直存 `public/` → 单机存储，横向扩容会卡住

**Prevention:** 首发即可切 OSS/COS，避免后期迁移图片。
**Phase:** 部署阶段（与 Pitfall 6 联动：改存储要同步改小程序合法域名）。

---

## Technical Debt Patterns

| Shortcut | Immediate Benefit | Long-term Cost | When Acceptable |
|----------|-------------------|----------------|-----------------|
| vendor/ 进 git | 开箱即用 | 不可审计、无法 `composer audit`、合并冲突 | 仅本地演示 |
| `.env.production` 进 git | 部署省心 | 密钥永久留痕 | 永不可接受 |
| `APP_DEBUG` 不写 | 少一行配置 | 生产泄 SQL/堆栈 | 永不可接受 |
| 用编译产物 PC 端 | 立刻上线 | 无法改样式/结构 | v1 可接受（PROJECT.md 已定） |
| CORS `*` | 联调方便 | CSRF 攻击面 | 仅本机开发 |
| `queue:listen` 不起 | 部署步骤少 | 短信/自动取消/退款全失效 | 永不可接受 |
| 后台路径 `/admin` 不改 | 不用重新打包 | 被扫描爆破 | 不可接受 |

---

## Process Pitfalls — 团队协作与上线流程

### Process 1: "先跑通再补安全"
**What goes wrong:** 把 Pitfall 1/2/3/12/18 全部留给"上线后迭代"，但真实交易一开通就被打。
**Prevention:** `PROJECT.md` 里"上线前安全加固"必须是 go-live 的 blocking 项，不能顺延。

### Process 2: 微信三件套（小程序类目 / 支付商户号 / 合法域名）串行处理
**What goes wrong:** 三者各有 1-7 天审核/配置周期，串行做会把上线拖一周以上。
**Prevention:** 并行启动：小程序类目提审、微信支付商户号配置 + APIv3 密钥设置、合法域名配置同时进行。

### Process 3: 备份策略未覆盖 `.env` / `runtime/certs/` / `public/upload/`
**Prevention:** 上线 Runbook 列清单：代码 + 数据库 + .env + runtime/certs + public/upload；演练一次恢复。

### Process 4: 没有预发布环境
**What goes wrong:** 微信小程序"体验版"就是利用 preview 环境的最小成本方案；很多人跳过直接发正式。
**Prevention:** 至少用小程序体验版 + H5 测试域名做一次全流程真实支付（0.01 元 + 退款）。

---

## Phase-Specific Warnings（按 v1 里程碑的阶段映射）

| Phase / 阶段 | 必看 Pitfall | 关键动作 |
|--------------|--------------|----------|
| 服务器环境搭建 | #17 宝塔伪静态冲突；#20 Node 版本 | 删默认静态转发；nvm 钉 Node |
| Tigshop 安装初始化 | #1 删除 install/；#12 APP_DEBUG=false；#19 钉 think 版本 | 安装后立刻删 install/ + 改 .env |
| 域名 + HTTPS | #23 OSS 存储决定；#3 CORS | 切 OSS/COS 同步配置 |
| 管理后台上线 | #22 改后台路径；#18 屏蔽 Tool.php | 重打包 admin 或绑二级域名 |
| PC 商城上线 | #13 SSR 源码不在仓库 | 接受编译产物 + Supervisor 守护 Node |
| H5 移动商城上线 | #6 合法域名 | 配置 download/uploadFile 域名 |
| 微信小程序提审 | #4 类目选自营；#6 合法域名 | 清理"入驻/招商"字样 |
| 微信支付对接 | #5 公钥 vs 证书模式；#14 短信审核；#8 队列守护 | 0.01 元真实支付+退款演练 |
| 上线前安全加固 | #1 #2 #3 #12 #18 | go-live blocking checklist |
| 运营期 | #7 swoole 重启；#8 队列监控；#16 备份 | Runbook 化 |

---

## Sources

- [Tigshop 部署失败常见问题](https://www.tigshop.com/course/tigshop-php/37733381321433342) — 官方 FAQ
- [Tigshop 安装失败自查的几种方法](https://www.tigshop.com/course/tigshop-php/627442744978079106) — 官方自查清单（含 `filterData` 报错 / `composer install` 失败模式）
- [Tigshop Swoole 部署常见问题](https://www.tigshop.com/course/tigshop-php/557355443018555925) — 常驻进程重启要求
- [Tigshop 后台图片上传失败](https://www.tigshop.com/course/tigshop-php/547355552703446650) — 权限 + 云存储配置
- [Tigshop 短信发送失败常见问题](https://www.tigshop.com/course/tigshop-php/337361326439894669) — 队列/签名/模板三类原因
- [Tigshop 小程序部署常见问题](https://www.tigshop.com/course/tigshop-php/187491767933485125) — 提审字段
- [Linux/宝塔部署教程](https://www.tigshop.com/course/tigshop-php/7967185949630559264) — 官方伪静态模板
- [Tigshop README / 授权](https://github.com/tigshop/tigshop) — "Powered by Tigshop" 授权条款
- [Tigshop 授权购买和服务协议](https://www.tigshop.com/terms/purchaseAgreement) — 域名配额
- [微信支付商户平台 APIv3 文档](https://pay.weixin.qq.com/doc/v3/merchant/4012068086) — 平台证书 vs 公钥
- [微信支付公钥模式迁移踩坑](https://blog.csdn.net/weixin_52450014/article/details/143781125) — `Illegal base64 character 2d` 等错误对照
- [Tigshop 论坛 - 微信支付平台证书配置 bug](https://www.tigshop.com/forum/post/617468846842115153) — 真实故障样本
- [Tigshop 论坛 - 安装后 .env / install.lock 未生成](https://www.tigshop.com/forum/post/337611173584265838)
- [think-queue Redis 队列任务不执行](https://github.com/top-think/think-queue/issues/79) — 上游 issue
- [小程序商城资质指南（知乎专栏）](https://zhuanlan.zhihu.com/p/542028583)
- [电商小程序 EDI/ICP 区别（中企百通）](https://www.miibt.com/show-48-5202-1.html) — 自营 vs 平台的关键区别
- [微信小程序提交审核失败常见原因（CRMEB）](https://www.crmeb.com/ask/thread/32792)
- 本仓库 `.planning/codebase/CONCERNS.md` — 硬编码 JWT / CORS / 安装脚本 / vendor 提交 / 默认密码 / 上传校验等代码级证据

---

*Pitfalls research: 2026-09-19. 用于 fastshop v1（部署+微信支付+小程序+加固）roadmap 的风险预警。*
