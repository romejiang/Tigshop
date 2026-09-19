# Phase 2: 服务器 Docker 化部署 - Research

**Researched:** 2026-09-19
**Domain:** 生产 Docker 部署（ThinkPHP 8 后端容器化 + 阿里云 OSS/CDN 前端静态分发 + Caddy 反代 HTTPS）
**Confidence:** HIGH（核心链路均有 Phase 1 实测或官方文档支撑；阿里云控制台细节部分 MEDIUM）

## Summary

本阶段把 Tigshop 以**前后端分离**形态部署到阿里云 ECS：后端五容器（nginx / php-fpm / mysql / redis / queue）独立 compose project 隔离运行，nginx 仅绑 `127.0.0.1:8080`，由宿主机 Caddy 反代 `api.shop.everythingisnumber.cn` 并自动签发 HTTPS；Admin/H5 前端本地构建后经 `ossutil64` 上传 OSS bucket，由阿里云 CDN 分发 `h5.`/`admin.` 子域。数据库用安装向导全新初始化（不搬本地数据）。

关键研究发现：

1. **最大的坑在 compose override 自动加载**：仓库根的 `docker-compose.override.yml`（本地开发用，含宿主端口绑定与 bind mount）在不带 `-f` 参数的 `docker compose` 命令下会**自动合并**——服务器上直接 `docker compose up -d` 会静默套用本地开发配置。生产必须用显式 `-f docker-compose.yml -f docker-compose.prod.yml`，脚本内钉死。`[VERIFIED: docs.docker.com compose 多文件合并官方文档]`
2. **上游 CORS 中间件是全局注册的**，硬编码 `Access-Control-Allow-Origin: *` 且对 OPTIONS 短路返回 200。D-11 要求"nginx 层限定两个源"，**仅靠 add_header 不行**（会产生双 ACAO 头）——必须 `fastcgi_hide_header` 屏蔽应用发出的全部 `Access-Control-*` 头后由 nginx 重新签发。[VERIFIED: php/app/middleware.php + php/app/middleware/AllowCrossDomain.php:41-59，本会话精读]
3. **安装向导 step=3 接受 JSON body**（`php://input`），参数为 `dbname/dbhost/dbport/dbpwd/dbuser/account/password/redishost/redisport/redispwd/redisselect`，可用 curl 完全脚本化驱动；生产下 `dbhost=mysql`、`redishost=redis`（compose 服务名）、`dbname` 必须填 `tigshop`（上游 str_replace bug）、库须预建（base compose `MYSQL_DATABASE=tigshop` 已满足）。[VERIFIED: php/public/install/index.php:363-397，本会话精读]
4. **超时订单自动取消**走 think-queue 延迟任务：`OrderQueueService` 调 `TigQueue::later(OrderCancelJob::class, $auto_cancel_order_minute * 60, ...)` → Redis 队列。queue 容器复用 php 镜像跑 `queue:listen`（Phase 1 已实证首次轮询即 running）。[VERIFIED: php/app/service/admin/queue/OrderQueueService.php:22、php/app/job/order/OrderCancelJob.php，本会话精读]
5. **本机工具链已就绪**：rsync 3.5.0、ossutil64 v1.7.13（`~/.ossutilconfig` 已存在，`[Credentials]` 单段）、aliyun CLI 3.5.0（profile `everything` Valid，region cn-beijing）。[VERIFIED: 本机实测 2026-09-19]

**Primary recommendation:** 交付 `scripts/` 目录下的幂等脚本 + 分步手册（D-00）；compose 生产文件显式 `-f` 双文件合并；nginx 生产站点配置屏蔽上游 CORS 头后自签双源白名单；安装向导用 curl step1→2→3 脚本化驱动后立即落 `install.lock`。

## User Constraints (from CONTEXT.md)

### Locked Decisions

- **D-00:** 服务器部署**全部由用户手工执行**——Claude 不直连生产服务器（服务器还跑着 fastcrm 等生产业务，部署有风险，用户要求亲自掌控）。交付物形态：所有服务器端操作固化为 `scripts/` 目录下的脚本 + 分步操作手册。脚本质量要求：幂等（可重复执行不破坏）、前置检查（环境/端口/依赖不满足即拒绝执行）、危险操作需显式确认、每步附验证方法、附回滚说明。敏感信息：脚本内用环境变量/参数占位（`SERVER_HOST`、`DEPLOY_USER` 等），不写死 IP/密码/密钥；脚本会进 public GitHub 仓库。Claude 的角色：写脚本、写验证步骤、审阅执行输出排错；用户的角色：执行、回贴输出。
- **D-01:** 阿里云 ECS：Alibaba Cloud Linux 3，8C / 14G RAM / 55G 可用磁盘，Docker 26.1.3 + Compose v2.27.0 已装
- **D-02:** 宿主机 80/443 已被 **Caddy** 占用（托管其他项目）；无宿主机 nginx。fastshop 不得抢占 80/443
- **D-03:** 服务器已有 8 个容器在跑（fastcrm、mongo、uptime-kuma 等），fastshop 全套进独立 compose project + 独立容器网络，天然隔离
- **D-04:** 8080 宿主端口空闲——fastshop nginx 容器绑 `127.0.0.1:8080`（仅本机回环，不对外），与本地开发端口一致
- **D-05:** 入口拓扑：**Caddy 反代 + 自动 HTTPS**。Caddyfile 加一段 `api.shop.everythingisnumber.cn → 127.0.0.1:8080`，Caddy 自动签/续 Let's Encrypt 证书，HTTP 自动跳 HTTPS
- **D-06:** 前端 HTTPS 由**阿里云 CDN 层**负责（CDN 加速域名挂免费证书），不进 Caddy
- **D-07:** `api.shop.everythingisnumber.cn` → 服务器后端（Caddy 反代）
- **D-08:** `h5.shop.everythingisnumber.cn` → CDN → OSS bucket `h5-shop-yang`（H5 静态站）
- **D-09:** `admin.shop.everythingisnumber.cn` → CDN → OSS bucket `admin-shop-yang`（Admin 静态站）
- **D-10:** DNS：api 子域 A 记录 → 服务器公网 IP；h5/admin 子域 CNAME → 阿里云 CDN 分配的 CNAME
- **D-11:** 前端（CDN 域名）调 API（api 子域）必然跨域 → 在 fastshop nginx 层配置 CORS 响应头（允许 h5/admin 两个源），**部署层配置实现，不改源码**；优先尝试复用上游自带 CORS 中间件配置项（如有），不够再 nginx 层补足
- **D-12:** 代码上服务器走 **rsync 直传**（不依赖国内→GitHub 的不稳定链路）；排除 `.git/`、`node_modules/`、本地 `.env*`；日常更新同法增量
- **D-13:** 数据库**全新安装向导**初始化（不搬本地测试数据）；店铺配置在服务器后台重新设置
- **D-14:** Admin/H5 生产构建在**本地 Mac** 完成（vite build / uniapp build:h5），产物上传 OSS；服务器不装 Node
- **D-15:** OSS 上传用 `ossutil64`，凭证**预配置于 `~/.ossutilconfig`**（或命名 profile），部署命令与任何入 git 文件**不内联 AccessKey**；endpoint `oss-cn-beijing.aliyuncs.com`
- **D-16:** CDN 缓存刷新用 `aliyun cdn RefreshObjectCaches --profile everything --region cn-beijing`（CLI 凭证已有）
- **D-17:** `APP_DEBUG=false`、安装向导完成后锁定（install.lock）、nginx 屏蔽 `/install` 路径
- **D-18:** 生产 compose override 修复 Phase 1 延期项：D-02（pecl redis 锁版本）、D-03（nginx API 正则锚定 `^/(api|adminapi|im)(/|$)`）、IN-01（去掉弱口令缺省回退，改必需环境变量）、IN-02（收紧 docroot PHP 执行范围）、IN-03（Redis requirepass）
- **D-19:** 生产环境 MySQL/Redis 端口**不绑宿主机**（容器内网访问）；调试时按需临时 `docker compose exec`
- **D-20:** 仅保证 `api.shop.everythingisnumber.cn` HTTPS 就绪可被小程序调用；合法域名配置与提审发布留 v2

### Claude's Discretion

- 生产 nginx 站点配置的具体写法（在 Phase 1 `docker/nginx/default.conf` 基础上改：去掉 PC/mobile/admin 静态服务、补 CORS、屏蔽 install）
- rsync 脚本的具体形式（shell 脚本 / Makefile / 文档命令序列）
- OSS 静态网站托管的细节配置（默认首页、404 回退 index.html 支持 SPA history 路由）

### Deferred Ideas (OUT OF SCOPE)

- PC 端商城上线（用户明确"暂时不上"）——后续按需加回，届时需启用 `php/public/pc` 或重新构建
- 微信小程序合法域名配置 + 提审发布 → v2（MP-01）
- 微信支付对接 → v2（PAY-01）
- 备份策略与监控告警 → v2（OPS-02；服务器已有 uptime-kuma 可接入）
- 上游同步工作流 → v2（UPSTREAM-01）

## Phase Requirements

| ID | Description | Research Support |
|----|-------------|------------------|
| DEPLOY-01 | 服务器上全部组件容器化运行（Nginx / PHP / MySQL / Redis / 队列 worker），与服务器上其他程序完全隔离 | §架构模式-生产 compose 拓扑：独立 compose project + 独立网络；base 复用 + prod 显式双文件合并 |
| DEPLOY-02 | 已备案域名绑定，HTTPS 证书生效 | §Caddy 反代（api 子域自动 HTTPS）+ §阿里云 CDN（h5/admin 免费证书） |
| DEPLOY-03 | 队列 worker 容器常驻运行，超时订单/通知任务正常消费 | §队列 worker：queue 容器 + OrderCancelJob 延迟任务链路与验证法 |
| DEPLOY-04 | 可调试：容器日志、shell、数据库均可访问，问题可定位 | §运维操作：`docker compose logs/exec`、`mysql` 客户端进容器、D-19 按需 exec |
| DEPLOY-05 | H5、管理后台可访问，注册→下单流程走通（PC 端不上） | §OSS 静态托管（SPA 404 回退）+ §CDN + 前端构建环境变量（CONTEXT 已给） |
| DEPLOY-06 | 部署层最小防护：APP_DEBUG=false、安装向导锁定、Nginx 屏蔽 install 路径 | §生产加固清单（D-17/D-18/IN-01..03 全部落点） |

## Architectural Responsibility Map

| Capability | Primary Tier | Secondary Tier | Rationale |
|------------|-------------|----------------|-----------|
| API 业务逻辑/鉴权/订单 | 容器内 PHP-FPM（后端） | — | ThinkPHP 多应用（api/adminapi），控制器-服务-模型分层 |
| API 的 TLS 终止与公网入口 | 宿主机 Caddy | — | D-05：Caddy 占 80/443，自动签续证书；fastshop nginx 只绑回环 8080 |
| API 内部路由/伪静态/CORS/PHP 执行范围 | 容器内 nginx | — | D-11/D-17/D-18：部署层实现，不改源码；rewrite + fastcgi 归属 fastshop nginx |
| 数据持久化 | 容器内 MySQL 8.0 / Redis 7.2 | — | D-19：仅容器网络可达，不绑宿主端口；named volume 持久化 |
| 异步任务（超时关单/通知） | 容器内 queue worker | Redis（队列通道） | think-queue，`QUEUE_DEFAULT=redis`，queue 容器常驻 `queue:listen` |
| 前端静态资源分发 | 阿里云 OSS + CDN | 本地 Mac（构建） | D-08/D-09/D-14：构建在本地，OSS 托管，CDN 加速 + HTTPS |
| 代码/产物传输 | rsync-over-SSH（服务器代码） / ossutil64（OSS 产物） | — | D-12/D-15：不依赖 GitHub 链路；凭证不落 git |
| DNS | 用户 DNS 控制台 | — | D-10：api→A 记录，h5/admin→CNAME；OPEN ITEM，用户操作 |

## Phase 1 资产盘点（本会话精读，VERIFIED）

### base compose（docker-compose.yml，直接继承）

五服务：`nginx`（nginx:1.27-alpine）、`php`/`queue`（同 build ./docker/php）、`mysql`（mysql:8.0，`MYSQL_DATABASE: tigshop` 预建库、healthcheck mysqladmin ping）、`redis`（redis:7.2-alpine）。**base 不含任何 ports 映射与源码挂载**——端口/bind mount 全在 override。named volumes：`mysql-data`、`redis-data`。[VERIFIED: docker-compose.yml:1-53 本会话精读]

**生产必须改的 base 项（D-18/IN-01/IN-03）：**
- `MYSQL_ROOT_PASSWORD: ${DB_ROOT_PASSWORD:-root123456}` 与 `MYSQL_PASSWORD: ${DB_PASSWORD:-tigshop123456}` 含弱口令缺省回退（docker-compose.yml:31,34）→ 生产文件改为 `${DB_ROOT_PASSWORD:?required}` 形式（IN-01）
- redis 服务无 `command`/认证（docker-compose.yml:46-49）→ 生产加 `command: redis-server --requirepass ${REDIS_PASSWORD:?required}`（IN-03）

### 本地 override（docker-compose.override.yml，生产绝不可加载）

含 `nginx ports "${HTTP_PORT:-8080}:80"`、`./php:/var/www/html` bind mount、`zz-dev.ini` 挂载、`mysql 127.0.0.1:3307`、`redis 127.0.0.1:6380`。[VERIFIED: docker-compose.override.yml:1-28 本会话精读] **该文件随仓库 rsync 上服务器后，任何不带 `-f` 的 `docker compose` 命令都会自动合并它**——这是本阶段最高危的操作陷阱（详见 §Common Pitfalls P-01）。

### PHP 镜像（docker/php/Dockerfile，生产复用 + 一处锁定）

```dockerfile
FROM php:8.3-fpm
RUN apt-get update && apt-get install -y --no-install-recommends \
        libpng-dev libjpeg62-turbo-dev libfreetype6-dev \
        libzip-dev libonig-dev \
    && docker-php-ext-configure gd --with-freetype --with-jpeg \
    && docker-php-ext-install -j$(nproc) bcmath gd mysqli pdo_mysql zip \
    && pecl install redis \
    && docker-php-ext-enable redis \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /var/www/html
```
[VERIFIED: docker/php/Dockerfile:4-15 本会话精读]

- D-02 修复：`pecl install redis` → `pecl install redis-6.1.0`（或当前验证版本；见 §Standard Stack 版本核实）
- mbstring/curl/opcache 已经容器实测内置/默认启用（01-REVIEW 裁决 CR-01/CR-02/WR-01 误报证伪），**不要**听信旧评审再补这些扩展
- `zz-dev.ini`（opcache.validate_timestamps=1 / revalidate_freq=0）**不进生产**；生产需新增 `zz-prod.ini`（opcache 生产值，见 §Code Examples）

### nginx 站点（docker/nginx/default.conf，生产改造起点）

现状含 PC/mobile/admin/static 四个前端静态 location、`location ~ ^/(api|adminapi|im)` 未锚定结尾（D-03）、`location ~ \.php$` 全 docroot PHP 执行（IN-02）、`rewrite ... last; break;` 死代码（IN-05）。[VERIFIED: docker/nginx/default.conf:1-46 本会话精读] 生产改造清单见 §架构模式-P2。

### 上游 CORS 中间件（D-11 的关键事实）

`php/app/middleware.php` 全局注册 `\app\middleware\AllowCrossDomain::class` [VERIFIED: php/app/middleware.php:11 本会话精读]。该中间件逐字行为 [VERIFIED: php/app/middleware/AllowCrossDomain.php:25-59 本会话精读]：

```php
protected $header = [
    'Access-Control-Allow-Credentials' => 'true',
    'Access-Control-Max-Age' => 1800,
    'Access-Control-Allow-Methods' => 'GET, POST, PATCH, PUT, DELETE, OPTIONS',
    'Access-Control-Allow-Headers' => 'Authorization, Content-Type, If-Match, If-Modified-Since, If-None-Match, If-Unmodified-Since, X-CSRF-TOKEN, X-Requested-With,x-client-type,authorization,X-Shop-Id,Secret,X-Locale-Code',
];
// ...
$header['Access-Control-Allow-Origin'] = '*';
if ($request->method() == 'OPTIONS') {
    header("HTTP/1.1 200 OK");
    return response('', 200, $header);
}
return $next($request)->header($header);
```

含义：① 每条 API 响应都带 `ACAO: *` + `Allow-Credentials: true`（无效且过宽的 CORS 组合，CONCERNS.md 已登记代码级隐患，按"先用后改"不改源码）；② OPTIONS 被应用短路返回 200。D-11"nginx 层限定两个源"的正确实现 = **fastcgi_hide_header 屏蔽应用全部 Access-Control-* 头 + nginx map 白名单自签**（见 §Code Examples §CORS）。注意：因为应用 OPTIONS 短路返回 200 且不带 body，nginx 也可选择在 nginx 层直接短路 OPTIONS 返 204——两者等价，nginx 层短路更省一次 PHP 启动。

### 队列与超时关单链路（DEPLOY-03）

- `php/config/queue.php`：`default => env('QUEUE_DEFAULT','redis')`，redis 连接读 `REDIS_HOST/PORT/PASSWORD/SELECT` 环境变量 [VERIFIED: php/config/queue.php 本会话精读]——`.env` 的 `[QUEUE] DEFAULT = redis` + `[REDIS]` 段即全部配置，Redis requirepass 后向导写入的 `PASSWORD =` 会自动带上（向导替换逻辑见下）
- 超时关单：`OrderQueueService` 第 22 行 `app(TigQueue::class)->later(OrderCancelJob::class, $auto_cancel_order_minute * 60, $job_data)` [VERIFIED: php/app/service/admin/queue/OrderQueueService.php:22 本会话精读]；`OrderCancelJob::cancelUnPayOrder` 调 `OrderService::cancelOrder($order_id)` [VERIFIED: php/app/job/order/OrderCancelJob.php:14-18 本会话精读]
- 同目录还有 `OrderConfirmReceiptJob`（自动确认收货）、`OrderSettlementJob`（结算）、`autoAgreeReturnGoodsJob`——均为延迟任务，queue worker 存活即可全部消费 [VERIFIED: ls php/app/job/order/ 本会话]
- **验证法**：后台把"超时未支付自动取消"分钟数调到最小（如 1 分钟）→ H5 下单不支付 → `docker compose logs -f queue` 观察 job 消费 → 后台/数据库看订单状态流转为已取消

### 安装向导脚本化（DEPLOY-05/D-13/D-17，本会话精读 install/index.php）

路由链（Phase 1 已实测）：`GET/POST /api/install/index?step=N` → nginx API rewrite → `index.php?s=/api/install/index` → `public/index.php:18` install hook → `install/index.php`。

- **守卫**：`install.lock` 或 `.env` 任一存在即拒装 [VERIFIED: php/public/install/index.php:31-39 经 01-RESEARCH.md 引用]
- **step=1** 协议页 JSON；**step=2** 环境检测 JSON（17 项，含 `/public`、`/runtime` 目录可写检测）[VERIFIED: php/public/install/index.php:328-330 本会话精读——folder 数组为 `'/public',` `'/runtime',`]
- **step=3** 从 `php://input` 读 JSON body [VERIFIED: php/public/install/index.php:363-397 本会话精读]，参数逐字如下：

```php
$params = json_decode($paramStr, true);
$sql = $params['sql'] ?? 1;//1为纯净 2为demo
$dbName = trim($params['dbname']) ?? '';
$dbHost = trim($params['dbhost']) ?? '';
$dbPort = $params['dbport'] ? $params['dbport'] : '3306';
$dbUser = trim($params['dbuser']);
$dbPwd = trim($params['dbpwd']);
$admin = $params['account'] ?? 'admin';
$password = $params['password'] ?? '';
// redis数据库信息
$rbhost = $params['redishost'] ?? '127.0.0.1';
$rbport = $params['redisport'] ?? 6379;
$rbpw = $params['redispwd'] ?? '';
$rbselect = $params['redisselect'] ?? 0;
```

- **三个上游坑**（01-RESEARCH 已定位，服务器同样适用）：
  1. `dbname` 必须填 `tigshop`——向导用 `str_replace("NAME = test",...)` 写 .env，本仓库 `.example.env` 是 `NAME = tigshop`，替换不生效，库名永远是 tigshop [VERIFIED: install/index.php:517 + php/.example.env 本会话精读]
  2. `sql` 参数无效——第 441 行判 `$_POST['sql'] == 2`，JSON body 下 `$_POST` 恒空 → 永远导入 pure.sql [VERIFIED: install/index.php:441-445 本会话精读]
  3. 库必须预建——建库代码整段注释 [VERIFIED: install/index.php:467-482 本会话精读]；base compose `MYSQL_DATABASE: tigshop` 已预建
- **.env 写入逻辑**（决定服务器向导表单填什么）：`HOST = 127.0.0.1`→dbHost、`USER = username`→dbUser、`PASS = password`→dbPwd、`PORT = 3306`→dbPort、`HOST=127.0.0.1`→rbhost、`PORT=6379`→rbport、`PASSWORD =`→`PASSWORD ={rbpw}`、`SELECT = 1`→rbselect [VERIFIED: install/index.php:516-524 本会话精读]。服务器填：`dbhost=mysql`、`dbport=3306`、`dbuser=tigshop`、`dbpwd=<DB_PASSWORD>`、`dbname=tigshop`、`redishost=redis`、`redisport=6379`、`redispwd=<REDIS_PASSWORD>`、`redisselect=1`（与 `.example.env` 默认 `SELECT = 1` 对齐，也可 0）、`account=<管理员名>`、`password=<管理员密码>`
- **`.example.env` 已是 `DEBUG = false`** [VERIFIED: php/.example.env 本会话精读——`[APP]DEBUG = false`]，向导生成的 .env 天然满足 D-17 的 APP_DEBUG=false（无需额外改）
- **锁定**：向导成功后自行写 `install.lock`（installlog()）；D-17 双保险 = 脚本确认 `php/install.lock` 存在 + nginx 屏蔽 `/install` 路径。手动锁定命令：`echo "manual install" > php/install.lock`（01-RESEARCH 实测模式）
- **admin 密码哈希**：向导 `password_hash($password, PASSWORD_DEFAULT)` 后替换 SQL 里旧哈希，admin 账号密码即表单所填 [VERIFIED: install/index.php:390,447-453 本会话精读]

## Standard Stack

### Core（容器镜像——本阶段不引入任何新的语言包）

| Image / Tool | Version | Purpose | Why Standard |
|--------------|---------|---------|--------------|
| `nginx:1.27-alpine` | 1.27 | API vhost、伪静态、CORS、install 屏蔽 | Phase 1 实测通过，base 直接继承 [VERIFIED: docker-compose.yml:6] |
| `php:8.3-fpm`（自建 `./docker/php`） | 8.3.x | PHP-FPM + think CLI + queue worker 基座 | Phase 1 全链路实测（向导 17 项检测全绿）[VERIFIED: docker/php/Dockerfile:4 + 01-RESEARCH.md] |
| PECL `redis` 扩展 | **6.3.0** | Redis 客户端 | 本机 `fastshop-php:latest` 镜像（2026-09-19 由 `pecl install redis` 构建）实测 `phpversion("redis")` = `6.3.0`——即 PECL 当前版本，且已经 Phase 1 全部 UAT 验证与 PHP 8.3 兼容 [VERIFIED: 本机 `docker run fastshop-php php -r 'echo phpversion("redis");'` 输出 6.3.0]。D-02 锁定写法：`pecl install redis-6.3.0` |
| `mysql:8.0` | 8.0.x | 主库 | Phase 1 实测；base 已带 utf8mb4_0900_ai_ci + healthcheck [VERIFIED: docker-compose.yml:29-44] |
| `redis:7.2-alpine` | 7.2.x | 缓存/队列/JWT 黑名单 | Phase 1 实测；生产加 requirepass [VERIFIED: docker-compose.yml:47] |
| Docker Engine | 26.1.3 | 容器运行时 | 服务器既定事实（D-01） |
| Docker Compose | v2.27.0 | 编排 | 服务器既定事实（D-01）；`${VAR:?msg}` 必需变量语法在 Compose v2 全量支持 [CITED: docs.docker.com/reference/compose-file/interpolation] |

### Supporting（本机 Mac 工具链——用户手工执行侧）

| Tool | Version | Purpose | When to Use |
|------|---------|---------|-------------|
| `rsync` | 3.5.0 (protocol 32) | 代码增量直传服务器 | D-12 流水线 [VERIFIED: 本机 `rsync --version`] |
| `ossutil64` | v1.7.13 (`~/bin/ossutil64`) | 前端产物上传 OSS | D-15 [VERIFIED: 本机 `ossutil64 --version`]。**v1 无 `--profile` 参数**——只有 `-c/--config-file` 指定配置文件路径，凭证走默认 `~/.ossutilconfig` 的 `[Credentials]` 段（本机已存在）[VERIFIED: 本机 `ossutil64 --help` 全文无 profile 项；`-i/-k/-e` 内联覆盖参数存在但 D-15 禁止入 git] |
| `aliyun` CLI | 3.5.0 | CDN 缓存刷新 | D-16；profile `everything` 状态 Valid、region cn-beijing [VERIFIED: 本机 `aliyun configure list`]；`RefreshObjectCaches` 参数：`--ObjectPath`（必填，多 URL 换行分隔）、`--ObjectType`（File 默认/Directory/Regex/IgnoreParams）、`--Force`（bool）[VERIFIED: 本机 `aliyun cdn RefreshObjectCaches --help` 输出，API version 2018-05-10] |
| Node.js / npm | v26.8.2 | Admin/H5 生产构建 | D-14 本地构建 [VERIFIED: 本机 `node --version`] |

### Alternatives Considered

| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| Caddy 自动 HTTPS（api 子域） | certbot + 宿主机 nginx | 宿主机 80/443 已被 Caddy 占用（D-02），Caddy 反代一段配置即完成签/续证，不引入第二套 Web server |
| 前端 OSS+CDN | 服务器 nginx 直接托管静态站 | D-08/D-09 已定 OSS+CDN；服务器带宽/流量成本高，CDN 对国内终端用户更快 |
| `queue:listen` 常驻 | `queue:work --daemon` | 社区惯例推荐 daemon 性能高，但本项目任务量极小（超时关单/通知），listen 每任务起子进程的模式使 **rsync 更新代码后无需重启 worker**（每次任务重新加载框架），与"先用后改"迭代节奏匹配；崩溃由 compose `restart: unless-stopped` 兜底，无需 supervisor。保留 Phase 1 的 listen 方案 [ASSUMED——基于社区文档的权衡判断，见 Assumptions Log A5] |
| CDN 免费证书（3 个月手工续） | 付费正式证书 + 托管自动续签 / acme.sh+DNS API 自动化 | 免费证书 3 个月有效期、不支持续费托管（见 Pitfall P-05）；2 域名 × 4 次/年 = 8 张 < 20 张年配额，零成本但每季度手工；付费证书 ~数十元/年可自动托管。列 Open Question 由用户定 |

**Installation：** 本阶段无 `npm install` / `composer install` 类新增依赖。服务器侧全部来自 Docker Hub 官方镜像仓库（`docker compose pull` + `docker compose build` 拉取）；本机工具链均已安装（上表 VERIFIED）。

## Package Legitimacy Audit

本阶段**不安装任何 npm/PyPI/crates 包**——交付物为 compose 配置、nginx 配置、shell 脚本与文档；依赖仅为 Docker Hub 官方镜像与本机既有 CLI 工具。`package-legitimacy` seam 覆盖 npm/pypi/crates 三类注册表，无适用对象，逐项核实如下：

| Package | Registry | Age | Downloads | Source Repo | Verdict | Disposition |
|---------|----------|-----|-----------|-------------|---------|-------------|
| nginx（image `nginx:1.27-alpine`） | Docker Hub 官方 library | 多年 | 10 亿+ 拉取 | github.com/nginxinc/docker-nginx | OK | Approved（Phase 1 已用） |
| php（image `php:8.3-fpm`） | Docker Hub 官方 library | 多年 | 10 亿+ 拉取 | github.com/docker-library/php | OK | Approved（Phase 1 已用） |
| mysql（image `mysql:8.0`） | Docker Hub 官方 library | 多年 | 10 亿+ 拉取 | github.com/docker-library/mysql | OK | Approved（Phase 1 已用） |
| redis（image `redis:7.2-alpine`） | Docker Hub 官方 library | 多年 | 10 亿+ 拉取 | github.com/docker-library/redis | OK | Approved（Phase 1 已用） |
| phpredis/phpredis（PECL `redis-6.3.0`） | pecl.php.net | 14+ 年 | 主流扩展 | github.com/phpredis/phpredis | OK | Approved（本机镜像实测 6.3.0 工作中） |
| ossutil64 | 阿里云官方发布 | v1.7.13 | — | github.com/aliyun/ossutil | OK | 本机已装 |
| aliyun CLI | 阿里云官方发布 | 3.5.0 | — | github.com/aliyun/aliyun-cli | OK | 本机已装 |

**Packages removed due to [SLOP] verdict:** none
**Packages flagged as suspicious [SUS]:** none

## Architecture Patterns

### System Architecture Diagram

```text
                        ┌───────────────────────── 阿里云 ─────────────────────────┐
                        │                                                          │
浏览器 ──HTTPS──► CDN 加速域名 ──回源──► OSS bucket（静态网站托管）                  │
(h5/admin.shop.   (免费证书 3 个月)      h5-shop-yang / admin-shop-yang            │
 everythingisnumber.cn)                    ▲                                       │
                        │                  │ ossutil64 cp -r -u -f（本机执行）      │
                        └──────────────────┼───────────────────────────────────────┘
                                           │
浏览器/小程序 ──HTTPS──► api.shop.everythingisnumber.cn
（api 子域）              │ A 记录 → 服务器公网 IP
                          ▼
                 宿主机 Caddy :80/:443（既有，托管多站点）
                          │ 新增一个 site block：reverse_proxy 127.0.0.1:8080
                          │ 自动签发/续期 Let's Encrypt；HTTP→HTTPS 自动跳转
                          ▼
        ┌───── Docker compose project "fastshop"（独立网络 fastshop_default）─────┐
        │  nginx 容器（仅绑 127.0.0.1:8080:80）                                    │
        │    ├─ ^/(api|adminapi|im)(/|$) → rewrite → /index.php?s=...             │
        │    ├─ ^~ /install → 404（D-17 屏蔽）                                     │
        │    ├─ = /index.php → fastcgi php:9000（IN-02 收口，全 docroot 不再通用） │
        │    └─ CORS：hide 上游 Access-Control-* → map 白名单双源自签              │
        │         │ fastcgi                                                       │
        │         ▼                                                               │
        │  php-fpm 容器（/var/www/html = rsync 来的 php/ 源码，zz-prod.ini）       │
        │         ├────► mysql 容器（8.0，仅容器网络，named volume mysql-data）     │
        │         └────► redis 容器（7.2，requirepass，仅容器网络，redis-data）     │
        │                     ▲                                                   │
        │  queue 容器 ────────┘  php think queue:listen（常驻，延迟任务消费）        │
        └──────────────────────────────────────────────────────────────────────────┘
```

### Recommended Project Structure（新增资产，规划器可按粒度调整）

```text
repo-root/
├── docker-compose.prod.yml        # 生产增量：必需环境变量、requirepass、127.0.0.1:8080、生产 conf/ini、restart 策略
├── docker/
│   ├── nginx/prod.conf            # API-only vhost（由 Phase 1 default.conf 改造）
│   └── php/zz-prod.ini            # 生产 PHP 参数（opcache 生产值）
└── scripts/                       # D-00 交付形态：用户手工执行的脚本 + 手册
    ├── README.md                  # 分步操作手册（每步：命令 + 预期输出 + 回滚）
    ├── lib/preflight.sh           # 公共前置检查（被各脚本 source）
    ├── push-code.sh               # 【本机】rsync 增量直传服务器
    ├── build-admin.sh             # 【本机】vite build → admin-dist/
    ├── build-h5.sh                # 【本机】uni build:h5 → dist/build/h5
    ├── oss-upload.sh              # 【本机】ossutil64 同步产物到两个 bucket
    ├── cdn-refresh.sh             # 【本机】aliyun cdn RefreshObjectCaches
    └── server/                    # 【服务器】用户 SSH 上去执行
        ├── 00-preflight.sh        # docker/compose/磁盘/端口/rsync 探测
        ├── 10-up.sh               # 显式 -f 双文件 build+up（防 override 自动合并）
        ├── 20-install.sh          # curl 驱动安装向导 step1→2→3 + install.lock
        └── 30-verify.sh           # 容器状态/API 探针/队列消费/日志抽查
```

### Pattern 1: 生产 compose = base + prod 显式双文件（绝不让 override 自动加载）

**What:** 服务器上所有 compose 命令钉死为：
```bash
docker compose -f docker-compose.yml -f docker-compose.prod.yml <cmd>
```
**When to use:** 服务器侧一切 compose 操作（up/down/logs/exec/config）。
**Why（合并语义，决定写法）:** [CITED: docs.docker.com/compose/how-tos/multiple-compose-files/merge]
- 多 `-f` 按顺序合并，后者覆盖前者；`ports`/`expose` 等列表项是**拼接**（concatenate），`volumes` 按容器内挂载路径合并、`environment` 按变量名合并（后者赢），单值字段（image/command/mem_limit）后者替换前者
- **显式 `-f` 会关闭默认文件发现**——`docker-compose.override.yml` 不再自动加载。base 本身不含任何 ports（端口全在 override），所以 prod 文件里定义的就是最终端口全集，无拼接意外
- 项目隔离：`COMPOSE_PROJECT_NAME=fastshop`（或 `-p fastshop`）→ 独立网络 `fastshop_default`，与宿主机既有 8 容器（fastcrm/mongo/uptime-kuma 等）天然隔离（D-03）

**生产增量文件要点（对应 D-17/D-18/D-19）：**
```yaml
# docker-compose.prod.yml（骨架——值一律走环境变量，脚本会进 public 仓库）
services:
  nginx:
    restart: unless-stopped
    ports:
      - "127.0.0.1:${HTTP_PORT:-8080}:80"      # D-04：仅本机回环，Caddy 反代进来
    volumes:
      - ${DEPLOY_ROOT}/php:/var/www/html       # rsync 目标路径（bind mount）
      - ${DEPLOY_ROOT}/docker/nginx/prod.conf:/etc/nginx/conf.d/default.conf:ro
  php:
    restart: unless-stopped
    volumes:
      - ${DEPLOY_ROOT}/php:/var/www/html
      - ${DEPLOY_ROOT}/docker/php/zz-prod.ini:/usr/local/etc/php/conf.d/zz-prod.ini:ro
  queue:
    # command 继承 base：php /var/www/html/think queue:listen；restart 已在 base
    volumes:
      - ${DEPLOY_ROOT}/php:/var/www/html
      - ${DEPLOY_ROOT}/docker/php/zz-prod.ini:/usr/local/etc/php/conf.d/zz-prod.ini:ro
  mysql:
    restart: unless-stopped
    environment:
      MYSQL_ROOT_PASSWORD: ${DB_ROOT_PASSWORD:?必须设置 DB_ROOT_PASSWORD}   # IN-01：无缺省回退
      MYSQL_PASSWORD: ${DB_PASSWORD:?必须设置 DB_PASSWORD}
      # MYSQL_DATABASE=tigshop / MYSQL_USER=tigshop 继承 base 不动（向导 dbname 锁定 tigshop）
    # 无 ports——D-19 不绑宿主机
  redis:
    restart: unless-stopped
    command: ["redis-server", "--requirepass", "${REDIS_PASSWORD:?必须设置 REDIS_PASSWORD}"]  # IN-03
    # 无 ports——D-19 不绑宿主机
```
环境变量由服务器上一个**不入 git 的 env 文件**提供（`--env-file` 或 shell export；手册说明）。注意 `docker compose config` 可在本机预演插值结果再上传。

### Pattern 2: 生产 nginx API-only vhost（Phase 1 default.conf 的定向改造）

改造清单（每条对应决策/评审项）：
1. **删**四个前端静态 location（`/`、`/admin`、`/mobile`、`/static`）——前端全走 OSS，`php/public/pc|mobile|admin` 不部署（CONTEXT code_context）；`location / { return 404; }` 收口
2. **锚定 API 正则**（D-03）：`location ~ ^/(api|adminapi|im)(/|$)`；删 `last; break;` 死代码里的 `break`（IN-05）
3. **屏蔽 install**（D-17）：`location ^~ /install { return 404; }`（`^~` 前缀优先于正则，同时挡住 `/install/xxx` 与 `/install/index.php`）
4. **PHP 执行收口**（IN-02）：删 `location ~ \.php$`，改为仅 `location = /index.php` 走 fastcgi——所有 API 请求经 rewrite 收口到 `/index.php?s=...`，docroot 下任何其他 `.php`（含 storage 上传物）永不执行
5. **CORS 双源白名单**（D-11）：见 §Code Examples-CORS——关键是先 `fastcgi_hide_header` 屏蔽应用全局中间件发出的 `Access-Control-*`（上游硬编码 `*`，见前文盘点），再由 nginx `map` 按 Origin 白名单签发
6. `client_max_body_size 25m` 保留（与 php.ini `post_max_size` 对齐）

### Pattern 3: Caddy 反代段（宿主机唯一改动点）

[CITED: caddyserver.com/docs/quick-starts/reverse-proxy + /docs/automatic-https]
```caddyfile
api.shop.everythingisnumber.cn {
    reverse_proxy 127.0.0.1:8080
}
```
- 域名出现即自动 HTTPS：Caddy 自动向 Let's Encrypt 签发并续期，HTTP 自动 308 跳 HTTPS
- 生效方式：编辑 Caddyfile 后 `caddy reload --config <Caddyfile路径>`（零停机重载；若为 systemd 托管亦可 `systemctl reload caddy`）——路径/托管方式待用户确认（Open Question O2）
- 前置条件：DNS A 记录已生效、安全组 80/443 放行（既有站点在跑即已满足，D-02）；证书签发走 HTTP-01/TLS-ALPN-01，需要 80 可达
- 与既有站点共存：Caddyfile 多 site block 并列天然共存，新增一段不影响其他站点

### Pattern 4: OSS 静态网站托管（SPA history 路由）

[CITED: help.aliyun.com/zh/oss/user-guide/hosting-static-websites] 控制台对两个 bucket 各设一次：
- **默认首页** = `index.html`
- **默认 404 页** = `index.html`（"关键配置：让所有路由都重定向到应用入口"）
- **错误文档响应码** = `200`（文档明示 SPA 需选 200，"确保路由跳转返回正确状态码"）
- **子目录首页** = 不开通
ossutil64 v1 的 `bucket-website` 子命令可脚本化前两项，但"错误文档响应码=200"选项建议控制台确认（一次性操作，符合 D-00 手工执行模式）。

### Pattern 5: 队列 worker 常驻与验证（DEPLOY-03）

- base 已有 `queue` 服务：`command: php /var/www/html/think queue:listen`、`restart: unless-stopped`、依赖 mysql healthy + redis started [VERIFIED: docker-compose.yml:18-26]
- 消费验证闭环（写入手册）：后台"超时未支付自动取消"设 1 分钟 → H5 下单不支付 → `docker compose logs -f queue` 看到 `OrderCancelJob` 消费 → `docker compose exec mysql mysql -utigshop -p tigshop -e "SELECT order_id,order_status FROM `order` ORDER BY order_id DESC LIMIT 3"` 确认状态流转
- 部署代码更新后 listen 模式自动加载新代码（每任务起子进程），无需 `queue:restart` 仪式

### Anti-Patterns to Avoid

- **服务器上裸跑 `docker compose up -d`**：自动合并 `docker-compose.override.yml`（本地端口/bind mount 全被套用）——见 Pitfall P-01
- **nginx `add_header Access-Control-Allow-Origin` 但不 hide 上游头**：应用全局中间件已发 `ACAO: *`，双 ACAO 头浏览器直接判无效——见 Pitfall P-02
- **rsync `--delete` 不排除服务器状态文件**：会把服务器 `.env`、`install.lock`、`runtime/`、`public/storage/`（用户上传）全部删掉——见 Pitfall P-07
- **镜像内 COPY php/ 源码或 composer install**：vendor 随仓库提交，bind mount 进容器（Phase 1 Dockerfile 头注释既定红线）
- **CDN 回源 Host 配置遗漏**：CDN 源站类型选 OSS 域名时回源 Host 须为 OSS 域名而非加速域名（控制台默认正确处理，手工改时才需注意）[ASSUMED——控制台默认行为，执行时观察验证]

## Don't Hand-Roll

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| api 子域 TLS 签发/续期 | certbot + cron + 宿主机 nginx 配置 | Caddy `reverse_proxy` 一段配置 | 自动签/续 Let's Encrypt、HTTP→HTTPS 自动跳；宿主机 Caddy 已在跑（D-02/D-05），零新增组件 |
| 前端静态站服务 | 服务器 nginx 托 SPA + 手工证书 | OSS 静态网站托管 + CDN | D-06/D-08/D-09 已定；CDN 层 HTTPS + 国内分发速度；OSS 404→index.html(200) 原生支持 SPA history 路由 |
| worker 进程守护 | 容器内装 supervisor / 自写 watchdog | compose `restart: unless-stopped` | 一容器一进程；base 已配 [VERIFIED: docker-compose.yml:21] |
| 队列消费 | 自写 cron 扫表改订单状态 | think-queue `queue:listen` + 上游 `OrderCancelJob` 延迟任务 | 上游已实现 `TigQueue::later(..., $auto_cancel_order_minute*60, ...)` [VERIFIED: OrderQueueService.php:22]，worker 活着就消费 |
| CORS 实现 | 改上游 `AllowCrossDomain.php`（改源码，违背 D-11） | nginx `fastcgi_hide_header` + `map` 白名单 | 部署层实现；上游中间件全局注册且硬编码 `*`（见盘点），nginx 是唯一不动源码的收口点 |
| 密钥分发 | 脚本内联 AccessKey/DB 密码 | `~/.ossutilconfig`、`aliyun` profile、compose 环境变量占位 | D-00/D-15 红线：脚本进 public GitHub，任何密钥不落 git |
| 文件同步 | scp 全量 / git pull（国内链路不稳） | rsync `-a --delete` + 排除清单 | D-12；增量、幂等、可断点续传 |

**Key insight:** 本阶段的所有"功能"（HTTPS、SPA 托管、队列、CORS、进程守护）都有平台/上游现成能力，唯一需要"写"的是**编排与收口**——把既有能力按 D-00~D-20 的拓扑接起来，并把 Phase 1 遗留的三个加固点（IN-01/02/03）和正则缺陷（D-03）在部署层修掉。

## Common Pitfalls

### P-01: 服务器裸跑 `docker compose` 自动合并本地 override（最高危）

**What goes wrong:** 仓库根的 `docker-compose.override.yml` 随 rsync 上服务器后，任何**不带 `-f`** 的 `docker compose up/down/logs` 都会自动合并它——套用本地开发的全网卡 8080 绑定、`./php` 相对路径 bind mount、MySQL 3307/Redis 6380 宿主端口（违反 D-19 的隔离要求，把数据库暴露到宿主机网络栈）。
**Why it happens:** Compose 默认文件发现：无 `-f` 时自动读 `docker-compose.yml` + `docker-compose.override.yml`；显式 `-f` 才关闭该行为 [CITED: docs.docker.com/compose/how-tos/multiple-compose-files/merge — "using the configuration in compose.yaml and compose.prod.yaml but not the dev configuration in compose.override.yaml"]。
**How to avoid:** 服务器侧所有 compose 命令封装在脚本里，钉死 `docker compose -f docker-compose.yml -f docker-compose.prod.yml`；手册首屏警告；`10-up.sh` 前置检查里 grep 确认未意外加载 override（`docker compose -f ... config | grep 3307` 应为空）。
**Warning signs:** `docker compose ps` 出现 3307/6380 宿主端口映射；`config` 输出含 `zz-dev.ini`。

### P-02: CORS 双头——只加不屏蔽等于没配

**What goes wrong:** nginx 直接 `add_header Access-Control-Allow-Origin https://h5...`，但上游全局中间件每条响应已带 `Access-Control-Allow-Origin: *`（php/app/middleware.php 全局注册 [VERIFIED]）→ 响应出现**两个 ACAO 头**，浏览器判定 CORS 无效，前端全部跨域失败。
**Why it happens:** `add_header` 是追加不是替换；fastcgi 上游头默认透传。
**How to avoid:** 在 fastcgi location 内先屏蔽应用发出的全部 CORS 头再自签：
```nginx
fastcgi_hide_header Access-Control-Allow-Origin;
fastcgi_hide_header Access-Control-Allow-Credentials;
fastcgi_hide_header Access-Control-Allow-Methods;
fastcgi_hide_header Access-Control-Allow-Headers;
fastcgi_hide_header Access-Control-Max-Age;
```
然后在 server 层用 `map $http_origin` 白名单签发（完整配置见 §Code Examples-CORS）。[nginx add_header/hide_header 语义：ASSUMED——nginx 标准行为，执行时用 curl 实测验证（手册给验证命令）]
**Warning signs:** 浏览器控制台 "The 'Access-Control-Allow-Origin' header contains multiple values"；curl `-I` 看到两行 ACAO。

### P-03: 安装向导库名静默锁死 tigshop

**What goes wrong:** 向导 step=3 无论 `dbname` 填什么，`.env` 里库名永远是 `tigshop`（`str_replace("NAME = test",...)` 对本仓库 `.example.env` 的 `NAME = tigshop` 不生效）[VERIFIED: install/index.php:517 + .example.env 本会话精读]。
**How to avoid:** compose 的 `MYSQL_DATABASE` 保持 `tigshop` 不动（base 已是）；向导表单 `dbname` 直接填 `tigshop`。同理 `sql` 参数无效（永远 pure.sql——纯净库，恰是 D-13 想要的）、库必须预建（base 已预建）。

### P-04: `/install` 路径部署后仍可直达

**What goes wrong:** 向导虽被 `install.lock` 守卫（重访返"已安装"），但 `/install/index.php` 物理文件仍在 docroot 可被直接请求，暴露环境探测信息（step=2 返回 17 项环境检测 JSON）。
**How to avoid:** D-17 双层：① 向导完成后脚本确认 `php/install.lock` 存在；② nginx `location ^~ /install { return 404; }` 前缀优先匹配，连 `/install/index.php` 一起挡（配合 IN-02 的 `location = /index.php` 收口，docroot 其他 PHP 文件本就不再执行，此为显式 404 语义层）。

### P-05: CDN 免费证书只有 3 个月且不可自动续签

**What goes wrong:** 以为"挂免费证书"是一劳永逸——阿里云免费证书（现名"个人测试证书（免费版）"）有效期**仅 3 个月**、每自然年限 20 张、**不支持续费与托管自动续签**；CDN 侧免费证书自动续签功能已于 2023 年停止 [CITED: help.aliyun.com/zh/ssl-certificate/product-overview/notice-on-adjustment-of-service-policies-for-free-certificates 与 help.aliyun.com/zh/cdn/product-overview/terminate-automatic-renewal-of-free-ssl-certificates]。
**How to avoid:** 手册写明季度性手工续期步骤（申请→部署到 CDN，2 域名×4 次/年=8 张，配额内零成本）；或选付费正式证书开托管（自动续签）/acme.sh 自动化。列入 Open Question O1 由用户决策——**不阻塞本阶段上线**（首次签发即可用 3 个月）。
**Warning signs:** 证书到期前无告警（uptime-kuma 可加证书监控，v2 OPS-02 范围）。

### P-06: DNS 未生效先改 Caddyfile → 证书签发失败

**What goes wrong:** Caddyfile 加了域名段但 A 记录未解析到服务器，Caddy 持续签发失败重试（Let's Encrypt 速率限制风险）。
**How to avoid:** 手册顺序钉死：先 DNS A 记录 → `dig api.shop.everythingisnumber.cn` 本机验证 → 再改 Caddyfile reload → curl HTTPS 验证。

### P-07: rsync `--delete` 误删服务器运行态（数据级事故）

**What goes wrong:** `rsync -a --delete` 同步 `php/` 会把服务器上**本地不存在的文件**删掉：`.env`（向导生成）、`install.lock`、`runtime/`（日志/缓存）、`public/storage/`（用户上传的商品图等）——生产数据直接丢失。
**How to avoid:** 排除清单（脚本内置，逐条注释）：
```
--exclude='.git/' --exclude='node_modules/' --exclude='.env*'
--exclude='/php/.env' --exclude='/php/install.lock'
--exclude='/php/runtime/' --exclude='/php/public/storage/'
```
首次部署用**不带 `--delete`** 的同步；稳定后如需 `--delete` 必须带上述排除。`--dry-run` 预演写入手册。
**Warning signs:** rsync 输出 `deleting php/.env`——立即 Ctrl-C。

### P-08: 向导 step=3 的 Redis 密码与 SELECT 不写进 .env 的边界情况

**What goes wrong:** 向导 .env 替换 `PASSWORD =` → `PASSWORD ={redispwd}`（无空格追加）[VERIFIED: install/index.php:523]；若 `redispwd` 为空串则留下 `PASSWORD =` 空密码——而生产 Redis 已开 requirepass（IN-03），应用连不上 Redis，表现为验证码/JWT 黑名单/队列全部异常但无明显报错。
**How to avoid:** step=3 JSON 里 `redispwd` 必填且与 compose `REDIS_PASSWORD` 一致；`20-install.sh` 在向导完成后 grep `.env` 的 `PASSWORD =` 行非空校验；`redisselect` 填 `1`（与 `.example.env` 默认 `SELECT = 1` 对齐）。

### P-09: OSS 404 回退忘了选"错误文档响应码=200"

**What goes wrong:** 只把默认 404 页设成 index.html 而不改响应码——直接访问/刷新 `https://h5.../goods/123` 返回的是 **404 状态码**的 index.html；Vue Router 能渲染（内容对了），但 CDN 对 404 的缓存策略与监控告警都会误导，SEO/分享抓取判死链。
**How to avoid:** 静态网站托管配置四项一次做对：默认首页 index.html、默认 404 页 index.html、**错误文档响应码 200**、子目录首页不开通 [CITED: help.aliyun.com/zh/oss/user-guide/hosting-static-websites SPA 章节]。验证：`curl -o /dev/null -w '%{http_code}' https://h5.<domain>/some/deep/route` 应得 200 且内容为 index.html。

### P-10: MySQL 8.0 / Redis 7.2 版本特性

无需特殊处理——`mysql:8.0` 默认 `caching_sha2_password` 认证在 PHP 8.3 pdo_mysql/mysqlnd 下原生支持，Phase 1 已全链路实证（167 张表导入、下单流程走通）；`utf8mb4_0900_ai_ci` 已在 base compose 指定。Redis 7.2 与 pecl redis 6.3.0 组合 Phase 1 实证。[VERIFIED: Phase 1 UAT 结论，01-RESEARCH.md/STATE.md]

## Code Examples

### C-1: 生产 nginx 站点（docker/nginx/prod.conf 完整骨架）

```nginx
# FastShop 生产 API-only vhost
# 依据：Phase 1 docker/nginx/default.conf 改造（D-03/D-11/D-17 + REVIEW IN-02/IN-05）
map $http_origin $cors_allow_origin {
    default "";
    "https://h5.shop.everythingisnumber.cn"    $http_origin;
    "https://admin.shop.everythingisnumber.cn" $http_origin;
}

server {
    listen 80;
    server_name _;
    root /var/www/html/public;
    index index.php;
    client_max_body_size 25m;

    # D-17：安装向导屏蔽（^~ 前缀优先于正则，连 /install/index.php 一起挡）
    location ^~ /install {
        return 404;
    }

    # 前端静态站全部在 OSS（D-08/D-09），本服务只出 API
    location / {
        return 404;
    }

    # 用户上传文件（商品图等）仍需可达：纯静态、无 PHP 执行（IN-02 收口后天然安全）
    location /storage/ {
        try_files $uri =404;
    }

    # D-03：锚定结尾的 API 正则；IN-05：删掉死代码 break
    location ~ ^/(api|adminapi|im)(/|$) {
        # D-11：OPTIONS 预检在 nginx 层短路（省一次 PHP 启动；与应用中间件行为等价）
        if ($request_method = OPTIONS) {
            add_header Access-Control-Allow-Origin $cors_allow_origin always;
            add_header Access-Control-Allow-Credentials true always;
            add_header Access-Control-Allow-Methods 'GET, POST, PATCH, PUT, DELETE, OPTIONS' always;
            add_header Access-Control-Allow-Headers 'Authorization, Content-Type, X-Client-Type, X-Shop-Id, Secret, X-Locale-Code, X-Requested-With' always;
            add_header Access-Control-Max-Age 1800 always;
            return 204;
        }
        if (!-e $request_filename) {
            rewrite ^(.*)$ /index.php?s=$1 last;
        }
    }

    # IN-02：全 docroot 只有 index.php 可执行
    location = /index.php {
        fastcgi_pass php:9000;
        fastcgi_index index.php;
        include fastcgi_params;
        fastcgi_param SCRIPT_FILENAME $document_root$fastcgi_script_name;
        fastcgi_param PATH_INFO $fastcgi_path_info;

        # P-02：屏蔽上游全局中间件发出的 CORS 头（硬编码 ACAO:*），由 nginx 统一签发
        fastcgi_hide_header Access-Control-Allow-Origin;
        fastcgi_hide_header Access-Control-Allow-Credentials;
        fastcgi_hide_header Access-Control-Allow-Methods;
        fastcgi_hide_header Access-Control-Allow-Headers;
        fastcgi_hide_header Access-Control-Max-Age;
    }

    # 白名单外 Origin 不带 CORS 头（浏览器自动拦截）；白名单内回源显式允许
    add_header Access-Control-Allow-Origin $cors_allow_origin always;
    add_header Access-Control-Allow-Credentials true always;
    add_header Access-Control-Expose-Headers 'Authorization' always;
}
```

> 注：`add_header ... always` 保证非 2xx 响应（如 401）也带 CORS 头，否则前端 fetch 拿不到错误体。`map` 白名单外 origin 得到空串 = 不发 ACAO 头（$cors_allow_origin 为空时 nginx 发送空值头的边界行为，执行时用 curl 双源各测一次，若空串头有副作用则改 `if` 包裹写法）。[ASSUMED: nginx 空 map 值 + add_header 边界行为，执行期 curl 验证]

### C-2: Caddyfile 追加段

```caddyfile
api.shop.everythingisnumber.cn {
    reverse_proxy 127.0.0.1:8080
}
```
[CITED: caddyserver.com/docs/quick-starts/reverse-proxy] 生效：`sudo caddy reload --config /etc/caddy/Caddyfile`（路径以服务器实际为准——preflight 探测 `systemctl status caddy` / `ps aux | grep caddy`）。验证：`curl -sI https://api.shop.everythingisnumber.cn/api/install/index?step=1` 应 200/404（装后 404）且证书有效。

### C-3: 生产 PHP 参数（docker/php/zz-prod.ini）

```ini
; FastShop 生产 PHP 参数——zz-dev.ini 不进生产（D-18）
; opcache 生产值：不检查时间戳（代码变更靠 rsync 后重启 php 容器生效，手册写明）
opcache.validate_timestamps = 0
opcache.memory_consumption = 128
opcache.max_accelerated_files = 10000
opcache.jit = tracing
memory_limit = 256M
upload_max_filesize = 20M
post_max_size = 25M
expose_php = Off
display_errors = Off
log_errors = On
```
[opcache 指令名：ASSUMED——PHP 标准指令；zz-dev.ini 已实证 opcache 默认随镜像启用（01-REVIEW 裁决 WR-01），此处仅调参。`opcache.jit=tracing` 为 PHP 8.3 默认值，显式写出仅作文档]

### C-4: 安装向导脚本化驱动（scripts/server/20-install.sh 核心）

```bash
# 前置：容器已 up（10-up.sh），mysql healthy；变量 DB_PASSWORD / REDIS_PASSWORD / ADMIN_USER / ADMIN_PASS 已注入
BASE="http://127.0.0.1:8080"   # 服务器本机回环即可，无需经 Caddy/HTTPS
# step1 协议页（应返回 {"code":0,...}）
curl -sf "$BASE/api/install/index?step=1" | grep -q '"code":0' || { echo "step1 失败"; exit 1; }
# step2 环境检测（17 项应全 true）
curl -sf "$BASE/api/install/index?step=2" | tee /tmp/fs-step2.json | grep -q '"status":false' \
  && { echo "step2 环境检测存在未通过项"; exit 1; }
# step3 JSON body 提交（字段名逐字来自 install/index.php:376-396，本会话精读）
curl -sf -X POST "$BASE/api/install/index?step=3" \
  -H 'Content-Type: application/json' \
  -d "{
    \"dbname\": \"tigshop\",
    \"dbhost\": \"mysql\",
    \"dbport\": \"3306\",
    \"dbuser\": \"tigshop\",
    \"dbpwd\": \"${DB_PASSWORD}\",
    \"account\": \"${ADMIN_USER:-admin}\",
    \"password\": \"${ADMIN_PASS:?必须设置 ADMIN_PASS}\",
    \"redishost\": \"redis\",
    \"redisport\": 6379,
    \"redispwd\": \"${REDIS_PASSWORD:?必须设置 REDIS_PASSWORD}\",
    \"redisselect\": 1
  }" | grep -q '"code":0' || { echo "step3 失败"; exit 1; }
# D-17 锁定双保险 + P-08 校验
[ -f php/install.lock ] || echo "manual install" > php/install.lock
grep -q "^PASSWORD =.\+" php/.env || { echo "P-08: .env Redis 密码为空"; exit 1; }
grep -q "^DEBUG = false" php/.env || { echo "APP_DEBUG 非 false"; exit 1; }
```
[向导路由与守卫：VERIFIED 本会话精读 install/index.php；curl 探针模式与 01-RESEARCH.md §Code Examples 的 step 探针一致]

### C-5: 前端构建 + OSS 上传 + CDN 刷新（本机执行）

```bash
# Admin（D-14）：.env.production 已指向 https://api.shop.everythingisnumber.cn（CONTEXT code_context 既定）
cd view/Tigshop-Admin && npm ci && npm run build        # 产物 admin-dist/
# H5：VITE_API_URL/VITE_API_PREFIX 同既定
cd view/Tigshop-Uniapp && npm ci && npm run build:h5    # 产物 dist/build/h5/

# OSS 上传（D-15：凭证在 ~/.ossutilconfig，命令内无任何密钥；-u 增量 -r 递归 -f 免确认）
ossutil64 cp -r -u -f view/Tigshop-Admin/admin-dist/ oss://admin-shop-yang/
ossutil64 cp -r -u -f view/Tigshop-Uniapp/dist/build/h5/ oss://h5-shop-yang/
# [VERIFIED: 本机 ossutil64 v1.7.13 cp --help —— -r/--recursive、-u/--update、-f/--force 均存在]

# CDN 刷新（D-16；目录刷新用 ObjectType=Directory，单文件用默认 File）
aliyun cdn RefreshObjectCaches --profile everything --region cn-beijing \
  --ObjectPath 'https://admin.shop.everythingisnumber.cn/' --ObjectType Directory
aliyun cdn RefreshObjectCaches --profile everything --region cn-beijing \
  --ObjectPath 'https://h5.shop.everythingisnumber.cn/' --ObjectType Directory
# [VERIFIED: 本机 aliyun 3.5.0 cdn RefreshObjectCaches --help —— ObjectPath 必填、ObjectType 取值 File/Directory/Regex/IgnoreParams]
```

### C-6: rsync 代码直传（scripts/push-code.sh 核心，本机执行）

```bash
: "${SERVER_HOST:?}"; : "${DEPLOY_USER:?}"; DEPLOY_ROOT="${DEPLOY_ROOT:-~/fastshop}"
# 前置检查（D-00 脚本质量要求）
ssh -o ConnectTimeout=5 "${DEPLOY_USER}@${SERVER_HOST}" 'command -v rsync >/dev/null && docker version >/dev/null' \
  || { echo "服务器缺 rsync 或 docker，先按手册 00-preflight 处理"; exit 1; }
rsync -az --info=stats1 \
  --exclude='.git/' --exclude='node_modules/' --exclude='.env*' \
  --exclude='/php/.env' --exclude='/php/install.lock' \
  --exclude='/php/runtime/' --exclude='/php/public/storage/' \
  --exclude='/.planning/' --exclude='/.gsd/' --exclude='/docs/' \
  ./ "${DEPLOY_USER}@${SERVER_HOST}:${DEPLOY_ROOT}/"
# 稳定后可加 --delete（排除清单必须保留，P-07）；首版脚本不带 --delete
```

### C-7: 运维与调试命令（DEPLOY-04，手册 §运维）

```bash
CF="docker compose -f docker-compose.yml -f docker-compose.prod.yml"   # 钉死双文件（P-01）
$CF ps                                  # 容器状态
$CF logs -f nginx|php|queue|mysql|redis # 日志
$CF exec php bash                       # 进容器 shell
$CF exec mysql mysql -uroot -p"$DB_ROOT_PASSWORD" tigshop   # 连库（D-19：不绑宿主端口，exec 进容器连）
$CF exec redis redis-cli -a "$REDIS_PASSWORD"               # 连 Redis
$CF restart php queue                   # rsync 更新代码后重启（opcache 不查时间戳）
```

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| 阿里云免费证书 12 个月 + CDN 自动续签 | 个人测试证书 3 个月、年 20 张、不托管不续费 | 2023-11-14 起 | Pitfall P-05；手册含季度续期步骤或升级付费托管 [CITED: help.aliyun.com 政策调整通知] |
| Compose 默认文件名 `docker-compose.yml` | v2 推荐 `compose.yaml`（旧名仍兼容） | Compose v2 | 仓库沿用 `docker-compose.yml` 在 v2.27 完全可用，无需改名 [CITED: docs.docker.com 多文件文档仍示例 docker-compose.yml] |
| ossutil 1.x 单配置文件 | ossutil 2.0 引入 profile 配置 | 2024+ | 本机为 v1.7.13 无 `--profile`——脚本用默认 `~/.ossutilconfig`，不要照抄 2.0 文档 [VERIFIED: 本机 --help] |

**Deprecated/outdated:**
- `queue:work`（无 --daemon）单次执行模式：生产常驻勿用；本阶段用 `queue:listen`（理由见 Alternatives 表）
- 宝塔面板式"全能"nginx 配置（前端静态转发、WebSocket 块）：本阶段 API-only，全部删除（Phase 1 研究已禁加 /ws 块——开源版无 IM 应用）

## Environment Availability

| Dependency | Required By | Available | Version | Fallback |
|------------|------------|-----------|---------|----------|
| rsync（本机） | push-code.sh | ✓ | 3.5.0 | — [VERIFIED: 本机] |
| ossutil64（本机） | OSS 上传 | ✓ | v1.7.13，`~/.ossutilconfig` 已配 | — [VERIFIED: 本机] |
| aliyun CLI（本机） | CDN 刷新 | ✓ | 3.5.0，profile `everything` Valid | — [VERIFIED: 本机] |
| Node.js（本机） | 前端构建 | ✓ | v26.8.2 | — [VERIFIED: 本机] |
| Docker Engine（服务器） | 全部容器 | ✓ | 26.1.3（D-01 盘点事实） | — |
| Docker Compose（服务器） | 编排 | ✓ | v2.27.0（D-01） | — |
| 宿主机 Caddy（服务器） | api 子域反代/HTTPS | ✓ | 运行中（D-02，托管其他站点） | — |
| 8080 宿主端口（服务器） | fastshop nginx 回环绑定 | ✓ 空闲 | —（D-04） | — |
| rsync（服务器） | 接收 push-code | 未确认 | — | preflight 检测；缺失则 `dnf install -y rsync`（Alibaba Cloud Linux 3 为 dnf 系）[ASSUMED] |
| DNS 操作权（api A 记录 / h5/admin CNAME） | DEPLOY-02 | 用户操作 | — | CONTEXT open_items 既定 |
| OSS bucket `h5-shop-yang`/`admin-shop-yang` | 前端托管 | 已存在（CONTEXT） | — | ACL 公共读待确认（O3） |
| CDN 加速域名 ×2 | DEPLOY-02 | 待创建或复用（CONTEXT） | — | 控制台一次性创建 |
| 服务器 SSH | 用户执行脚本 | 用户自备（D-00） | — | Claude 不持有 |

**Missing dependencies with no fallback:** 无阻塞项——全部待确认项都有 preflight 检测 + 手册兜底步骤。

**Missing dependencies with fallback:** 服务器 rsync（preflight 检测 + dnf 安装指令）。

## Security Domain

`security_enforcement: true`（config.json），ASVS Level 1。本阶段性质：**部署层加固**，Phase 1 登记表中"仅生产暴露成立"的威胁（T-01/T-04/T-05）在本阶段落地修复 [VERIFIED: 01-SECURITY.md 威胁登记表]。

### Applicable ASVS Categories

| ASVS Category | Applies | Standard Control |
|---------------|---------|-----------------|
| V2 Authentication | 否（应用层 JWT，源码不改） | 代码级 JWT 硬编码密钥已在 CONCERNS.md 登记，"先用后改"策略暂缓 [VERIFIED: REQUIREMENTS.md Out of Scope] |
| V3 Session Management | 否（无 session，JWT 无状态） | — |
| V4 Access Control | 否（应用层 RBAC，源码不改） | — |
| V5 Input Validation | 否（应用层 validator，源码不改） | — |
| V6 Cryptography | 部分（TLS 层） | Caddy 自动 HTTPS（api 子域）+ CDN 证书（h5/admin）；禁止自签/明文 HTTP 对外 |
| V14 Configuration | **是（本阶段主战场）** | `APP_DEBUG=false`（向导生成的 .env 天然满足 [VERIFIED: .example.env]）、install.lock + nginx 屏蔽 /install（D-17）、MySQL/Redis 不绑宿主端口（D-19）、Redis requirepass（IN-03）、DB 口令必需环境变量无缺省（IN-01）、PHP 执行收口 index.php（IN-02）、密钥不落 git（D-00/D-15/D-16） |

### Known Threat Patterns for ThinkPHP 8 + Docker 部署栈

| Pattern | STRIDE | Standard Mitigation |
|---------|--------|---------------------|
| 弱默认口令进生产（root123456/tigshop123456 缺省回退） | Spoofing | `${VAR:?required}` 插值，未注入即拒绝启动（IN-01，Pitfall 联动 P-01 检查）[VERIFIED: docker-compose.yml:31,34 现状 + docs.docker.com 插值文档] |
| 上传目录 PHP 执行（upload-RCE 末环） | EoP/RCE | `location = /index.php` 唯一可执行入口 + `^~ /install` 404（IN-02/D-17）[VERIFIED: 01-REVIEW.md IN-02 攻击链描述] |
| Redis 容器网络内无认证访问 | Info Disclosure/Tampering | `redis-server --requirepass`（IN-03）+ 不绑宿主端口（D-19） |
| 安装向导重放/环境信息探测 | Tampering/Info Disclosure | install.lock + .env 双守卫（上游自带）+ nginx 层 404（D-17）[VERIFIED: install/index.php:31-39 守卫逻辑] |
| 数据库/缓存宿主端口暴露给同机其他容器或 LAN | Info Disclosure | prod 文件零 ports；仅 nginx 绑 127.0.0.1:8080（D-04/D-19）；preflight 用 `config` 校验无 3306/6379 映射 |
| CORS 过宽（`ACAO: *` + credentials） | Info Disclosure | nginx hide_header + map 双源白名单（Pitfall P-02）；代码级修复按"先用后改"留 CONCERNS.md |
| 供应链：PECL 扩展/镜像 tag 漂移 | Tampering | `pecl install redis-6.3.0` 锁版（D-02）；镜像 minor tag 漂移 Phase 1 已 accept（IN-04 维持） |
| 密钥经 git 泄漏（脚本进 public 仓库） | Info Disclosure | 脚本只含 `${VAR:?}` 占位；`.env`/`install.lock` 已 gitignored [VERIFIED: 01-SECURITY.md T-09 检测结论]；CONTEXT 建议部署后轮换曾明文出现的 AccessKey |

## Assumptions Log

| # | Claim | Section | Risk if Wrong |
|---|-------|---------|---------------|
| A1 | 服务器已装 rsync（Alibaba Cloud Linux 3 最小镜像未必自带） | Environment Availability | push-code.sh 失败——preflight 检测 + `dnf install -y rsync` 兜底，风险低 |
| A2 | 宿主机 Caddy 配置文件路径与 reload 方式（`caddy reload --config` vs `systemctl reload caddy`） | Pattern 3 / O2 | 手册给两种探测路径，用户执行时确认；不阻塞规划 |
| A3 | OSS bucket ACL 为公共读（或 CDN 回源已配鉴权） | Pattern 4 / O3 | 若私有 bucket，CDN 回源 403——控制台一次性确认/开启 OSS 回源鉴权 |
| A4 | CDN 免费证书 3 个月手工续期可接受（vs 付费托管/acme.sh） | Pitfall P-05 / O1 | 影响运维节奏不影响上线；用户决策 |
| A5 | `queue:listen` 适合本阶段生产任务量（超时关单/通知，低频） | Alternatives / Pattern 5 | 任务量暴涨时切换 `queue:work --daemon` + 部署后 restart 仪式；当前风险极低 |
| A6 | nginx 空 map 值 `add_header` 边界行为（白名单外 Origin 发空 ACAO 头是否有副作用） | C-1 注 | 执行期 curl 双源实测；若有问题改 `if` 包裹写法（手册备选写法） |
| A7 | CDN 控制台"源站类型=OSS 域名"时回源 Host 默认正确 | Anti-Patterns 末条 | 回源 404/403 时控制台检查回源 HOST 配置；一次性排查 |
| A8 | MySQL/Redis 镜像 minor tag 漂移可接受 | Security/IN-04 | Phase 1 已 accept，维持 |
| A9 | `opcache.jit=tracing` 等 ini 指令名按 PHP 8.3 标准 | C-3 | 拼写错误仅导致该指令被忽略（PHP 忽略未知 ini 不致命）；容器启动后 `php -i` 抽查 |

**说明：** 标记 [ASSUMED] 的项均为"执行时可当场验证"的操作细节，均已在脚本/手册内嵌验证命令——无需要用户事先拍板的架构级假设（A4 为例外，列 Open Question）。

## Open Questions

1. **CDN 证书策略：免费 3 个月手工续 vs 付费证书托管自动续 vs acme.sh 自动化？** — **RESOLVED（2026-09-19，plan-checker iteration 1）**：采用免费证书先上线，依据 CONTEXT D-06（前端 HTTPS 由阿里云 CDN 层负责）；季度手工续期步骤由 02-03 手册证书章节承载（P-05），未来可无缝切换付费托管/acme.sh 无需返工。
   - What we know: 免费证书 3 个月有效期、年 20 张配额、不支持托管续签；CDN 自动续签 2023 年已停 [CITED: help.aliyun.com 两份公告]；2 域名年耗 8 张在配额内
   - What's unclear: 用户对季度性手工操作的容忍度
   - Recommendation: 本阶段用免费证书先上线（不阻塞），手册写明续期步骤；O1 答案可在上线后随时切换，无需返工
2. **宿主机 Caddy 的管理方式**（配置文件路径、reload 命令、是否 systemd 托管） — **RESOLVED（2026-09-19，plan-checker iteration 1）**：由 scripts/server/00-preflight.sh 的双分支探测承载（`systemctl status caddy` / `ps -o args= -C caddy` 提取 --config 参数），02-03 手册 Caddy 章节按探测结果给两种 reload 写法，用户执行时现场确认。
   - What we know: Caddy 在跑且托管其他站点（D-02，CONTEXT 记录 pid）
   - What's unclear: Caddyfile 位置（/etc/caddy/Caddyfile 或其他）
   - Recommendation: preflight 脚本探测（`systemctl status caddy`、`ps -o args= -C caddy` 提取 --config 参数），手册给分支说明
3. **OSS bucket ACL 与 CDN 回源鉴权现状** — **RESOLVED（2026-09-19，plan-checker iteration 1）**：由 02-03 手册「一次性控制台准备」章节承载——bucket ACL 公共读或开启 CDN 回源鉴权二选一核对，属 D-00 模式下的一次性控制台操作，回源 404/403 时按手册故障排查附录检查回源 Host。
   - What we know: bucket 已存在（`h5-shop-yang`/`admin-shop-yang`）
   - What's unclear: 公共读还是私有；CDN 域名已建还是待建
   - Recommendation: 手册第一步控制台核对；私有则开"OSS 回源鉴权"或改公共读（静态站标准做法）

## Sources

### Primary (HIGH confidence)

- 本会话精读（VERIFIED，逐行引用见正文）：
  - `docker-compose.yml` / `docker-compose.override.yml`（Phase 1 base/override 全貌）
  - `docker/php/Dockerfile`、`docker/php/zz-dev.ini`、`docker/nginx/default.conf`
  - `php/public/install/index.php:363-397,400-535`（step=3 JSON 参数、.env 替换逻辑、三大上游坑）
  - `php/app/middleware.php` + `php/app/middleware/AllowCrossDomain.php:25-59`（全局 CORS 中间件硬编码 `*`）
  - `php/config/queue.php`（redis 连接读 REDIS_* env）、`php/app/service/admin/queue/OrderQueueService.php:22`、`php/app/job/order/OrderCancelJob.php`（超时关单延迟任务链）
  - `php/.example.env`（`DEBUG = false` 默认）
  - `.planning/phases/01-mac-docker/deferred-items.md`（D-02/D-03）、`01-REVIEW.md`（IN-01..05）、`01-SECURITY.md`（T-01/T-04/T-05 移交项）
- 本机实测（VERIFIED）：
  - `ossutil64 --version` v1.7.13 + `--help`（无 --profile，有 -c/-i/-k/-e）+ `cp --help`（-r/-u/-f）
  - `aliyun version` 3.5.0 + `aliyun configure list`（profile everything Valid）+ `aliyun cdn RefreshObjectCaches --help`（ObjectPath/ObjectType/Force，API 2018-05-10）
  - `docker run fastshop-php php -r 'echo phpversion("redis");'` → 6.3.0（PECL 当前版，D-02 锁定目标）
  - rsync 3.5.0 / node v26.8.2 / docker compose v5.1.4（本机）

### Secondary (MEDIUM confidence)

- [docs.docker.com/compose/how-tos/multiple-compose-files/merge](https://docs.docker.com/compose/how-tos/multiple-compose-files/merge/) — 多文件合并语义（ports 拼接/volumes 按挂载路径/environment 按名/显式 -f 关闭 override 自动发现）
- [docs.docker.com/reference/compose-file/interpolation](https://docs.docker.com/reference/compose-file/interpolation/) — `${VAR:?msg}` 必需变量语法
- [caddyserver.com/docs/quick-starts/reverse-proxy](https://caddyserver.com/docs/quick-starts/reverse-proxy) + [/docs/automatic-https](https://caddyserver.com/docs/automatic-https) — Caddyfile 反代最简写法、自动 HTTPS、`caddy reload`
- [help.aliyun.com/zh/oss/user-guide/hosting-static-websites](https://help.aliyun.com/zh/oss/user-guide/hosting-static-websites) — 静态网站托管四项配置（默认首页/404 页 index.html/响应码 200/子目录首页不开通）
- [help.aliyun.com/zh/ssl-certificate/product-overview/notice-on-adjustment-of-service-policies-for-free-certificates](https://help.aliyun.com/zh/ssl-certificate/product-overview/notice-on-adjustment-of-service-policies-for-free-certificates) — 免费证书 3 个月/年 20 张
- [help.aliyun.com/zh/cdn/product-overview/terminate-automatic-renewal-of-free-ssl-certificates](https://help.aliyun.com/zh/cdn/product-overview/terminate-automatic-renewal-of-free-ssl-certificates) — CDN 免费证书停止自动续签

### Tertiary (LOW confidence)

- think-queue work vs listen 社区文档（[看云 think-queue 文档解析](https://www.kancloud.cn/xiaoxiaoniao/enna/2550520)、[cnblogs 区别对比](https://www.cnblogs.com/obeigong/p/16479215.html)）——"生产用 daemon"系通用建议，本项目按 A5 权衡保留 listen
- nginx `add_header`/`fastcgi_hide_header` 精确语义与空 map 值边界——标准知识，执行期 curl 实测兜底（A6）

## Project Constraints (from CLAUDE.md)

`.claude/CLAUDE.md` 中对本阶段可执行的指令：

| 指令 | 对本阶段的约束 |
|------|----------------|
| 核心策略"先部署上线、在真实运营中迭代细节" | 研究推荐均为最小可用路径；不做超出 DEPLOY-01..06 的预先优化 |
| Tech stack 锁定 PHP 版（ThinkPHP 8），不考虑 Java 版 | 无影响（本阶段纯部署） |
| "Powered by Tigshop" 版权标识原则上保留 | 前端构建不剥离版权标识 |
| 首发仅微信支付（v2 PAY-01），本阶段支付可后续配置 | DEPLOY-05 下单流程验证到支付前为止 |
| 国内云服务器 + 已备案域名，无跨境需求 | CDN 加速区域选中国大陆（需备案，已满足） |
| 源码"最小改动"约束（小调整允许，禁大改，保持上游可同步） | 本阶段**零源码改动**——CORS 收紧走 nginx（D-11），加固走 compose/nginx（D-17/D-18），全部部署层 |
| GSD Workflow Enforcement | 本研究经 `/gsd-plan-phase` 研究子代理产出，符合流程 |
| Anti-pattern：每次请求新建 Axios 实例、空 catch、混用命名 | 本阶段不触碰前端/PHP 源码，仅注意脚本质量（set -euo pipefail、显式错误输出） |

## Metadata

**Confidence breakdown:**
- Standard stack: HIGH — 全部镜像/工具经 Phase 1 实测或本机实测版本核实（pecl redis 6.3.0 为运行中镜像实测值）
- Architecture: HIGH — 拓扑来自 CONTEXT.md 锁定决策（D-00~D-20）+ Phase 1 资产本会话精读；compose 合并语义/Caddy/OSS 托管均有官方文档
- Pitfalls: HIGH — P-01/P-02/P-03/P-04/P-07/P-08 均基于本会话精读的代码事实或官方文档；P-05 有阿里云官方公告；P-09 官方文档
- 阿里云控制台操作细节（CDN 建域/证书挂载/OSS 回源）: MEDIUM — 一次性控制台操作，手册 + 用户执行模式（D-00）天然容错

**Research date:** 2026-09-19
**Valid until:** 2026-10-19（Docker 镜像 tag 与阿里云控制台 UI 可能漂移；阿里云免费证书政策与 ossutil v1 行为已按当前文档核实）
