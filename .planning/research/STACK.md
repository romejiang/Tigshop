# Technology Stack — Production Deployment

**Project:** FastShop (Tigshop PHP edition) — deploying to a domestic China cloud server
**Researched:** 2026-09-19
**Scope:** Server provisioning, runtime, build tooling for taking the existing Tigshop codebase live. Application stack (ThinkPHP 8 / Vue3 / Uniapp) is fixed and not re-evaluated here.
**Overall confidence:** HIGH for runtime versions (verified against the install wizard in-repo); MEDIUM for capacity sizing (workload-dependent).

---

## TL;DR — Recommended Production Baseline

| Layer | Pick | Version | Confidence |
|-------|------|---------|------------|
| Cloud server | 阿里云 ECS 或腾讯云 CVM,2 vCPU / 4 GB / 60 GB ESSD 起步 | — | HIGH |
| OS | Ubuntu 22.04 LTS(或 Alibaba Cloud Linux 3) | 22.04 LTS | HIGH |
| PHP | **PHP 8.3.x**(FPM 模式) | 8.3.latest | HIGH |
| Web server | **Nginx** + PHP-FPM(不要 Apache,不要 Swoole 起步) | 1.24+ | HIGH |
| Database | **MySQL 8.0**(云 RDS 优先,自建次之) | 8.0.36+ | HIGH |
| Cache/Queue | **Redis 7.2.x** | 7.2.latest | HIGH |
| Node(仅构建) | **Node 22 LTS (Jod)** —— 官方文档钉版 22.12.0 | 22.12.0 | HIGH |
| 进程管理 | **systemd unit**(优于 Supervisor) | 系统自带 | MEDIUM |
| SSL | 云厂商免费证书(阿里云/腾讯云)或 acme.sh + Let's Encrypt | — | HIGH |
| 对象存储 | 阿里云 OSS 或腾讯云 COS(避免本地存储撑爆磁盘) | — | HIGH |

**红线(明确不要):**
- ❌ PHP 8.0/8.1 — Tigshop 安装脚本硬性要求 **PHP ≥ 8.2**(`php/public/install/index.php:96-98`)
- ❌ PHP 8.4 — swoole/redis 等 PECL 扩展生态刚跟上,首个生产版本不冒险
- ❌ MySQL 5.7 — 2023-10 已 EOL,无安全补丁
- ❌ CentOS 7 / CentOS Stream 8 — 已 EOL
- ❌ Apache — 新项目无理由选择,Nginx + PHP-FPM 是国内 PHP 电商部署事实标准
- ❌ Swoole 作为首发运行时 — `topthink/think-swoole ^4.0` 虽内置,但引入常驻内存复杂度(内存泄漏、热重载、连接池调优);单机 PHP-FPM 已能支撑首年交易量
- ❌ Node 24+ — Uniapp 3.0.0-alpha 工具链在 Node 22 上验证过,Node 24 可能触发构建警告/失败
- ❌ 宝塔面板(BT.cn)— 额外的 Web 攻击面、与 `.env`/`config/` 权限模型冲突、运维依赖 GUI 不可复制;若团队极度熟悉可作为临时方案,但不进 STACK 推荐

---

## Recommended Stack(分项详述)

### 1. 服务器规格与地域

| 项 | 推荐 | Why |
|----|------|-----|
| 机型 | 2 vCPU / 4 GB 内存 / 60 GB ESSD(或云 SSD) | Tigshop 是单体 PHP 应用 + MySQL + Redis 同机部署;4 GB 是 PHP-FPM + MySQL 8.0 + Redis 7.2 三者共存的最低舒适水位。2 GB 会让 MySQL 8.0 默认配置都难跑顺 |
| 带宽 | 5 Mbps 起步(电商图片走 OSS + CDN 后够用) | 图片全部走对象存储,源站只承担 API 和 HTML |
| 地域 | 距目标用户最近的可用区;若面向全国,选华东/华北骨干节点 | 减少 RTT |
| 备案 | 域名已完成 ICP 备案(项目约束已满足) | 未备案域名无法在国内云上做 80/443 |
| 数量 | v1 单机起步;不建议一开始拆微服务 | Tigshop 设计为单机可跑;后续再考虑 RDS/OSS/Redis 分离 |

**扩容信号:** CPU 持续 > 60%、MySQL 慢查询增多、Redis 内存 > 70% —— 先把 MySQL 拆到云 RDS,再把 Redis 拆到云 Redis,最后升 ECS 规格。

### 2. 操作系统

| 项 | 推荐 | Why |
|----|------|-----|
| 发行版 | **Ubuntu 22.04 LTS** | 5 年安全更新到 2027-04,软件源新(默认 PHP 8.1 可一键升到 8.3 via `ppa:ondrej/php`),中文教程与阿里云/腾讯云镜像都完备 |
| 备选 | Alibaba Cloud Linux 3 | 阿里云原生,内核针对 ECS 调优;软件包生态略逊于 Ubuntu,但稳定 |
| 避免 | CentOS 7(EOL 2024-06)、CentOS Stream 8(EOL 2024-05)、Debian 10(EOL) | 没有安全补丁 |
| 内核 | 保持默认,开启自动安全更新(`unattended-upgrades`) | 降低运维负担 |

### 3. PHP 运行时

**版本:PHP 8.3.x(最新 patch)**

| 决策点 | 结论 | 依据 |
|--------|------|------|
| 最低版本 | **PHP 8.2** | Tigshop 安装脚本硬性拦截 `if ('8.2.0' > phpversion())`(`php/public/install/index.php:96-98`),高于 `composer.json` 声明的 8.0 |
| 推荐版本 | **PHP 8.3.x** | 生态完全成熟,所有需要的 PECL 扩展(swoole 5.1+、redis 6.x、gd、bcmath)都有稳定版本;PHP 8.2 已进入 security-only 阶段(到 2026-12) |
| 暂不上 | PHP 8.4 | 2024-11 发布,PECL 扩展生态刚跟上;首个生产版本先用 8.3 稳一年,2026 年 Q4 再评估升 8.4 |
| 运行模式 | **PHP-FPM**(配合 Nginx) | Tigshop 的 `config/swoole.php` 虽存在,但安装脚本对 swoole 扩展**不强制**(状态展示但不阻塞),表明官方认可 FPM 是默认路径 |

**必装扩展**(安装脚本逐项自检,缺一无法通过):

```
php8.3-fpm        # FPM 进程管理器
php8.3-cli        # CLI(跑 think 命令、queue worker)
php8.3-mysql      # pdo_mysql + mysqli(安装脚本检查 mysqli_connect)
php8.3-redis      # Redis 客户端(检查 extension_loaded('redis'))
php8.3-gd         # 图像处理(检查 gd_info;商品缩略图、二维码)
php8.3-curl       # HTTP 客户端(检查 curl_init;微信支付回调、第三方 SDK)
php8.3-bcmath     # 高精度数学(检查 bcadd;金额计算)
php8.3-mbstring   # 多字节字符串(ThinkPHP 8 核心要求)
php8.3-xml        # XML 解析(easywechat 微信支付回调)
php8.3-zip        # 压缩(Excel 导入导出 phpspreadsheet)
php8.3-opcache    # 字节码缓存(生产必备,默认开启)
php8.3-json       # JSON(PHP 8 内置,装包保平安)
php8.3-ctype      # ThinkPHP 8 核心要求
php8.3-fileinfo   # 文件 MIME 检测(上传)
php8.3-openssl    # HTTPS/JWT(检查 openssl_encrypt)
```

**可选(不装也能跑过安装):**
- `php8.3-swoole` — 仅当未来切换到 Swoole 运行时再装
- `php8.3-imagick` — GD 已够,imagick 仅在对图像质量有更高要求时加装

**PHP-FPM 关键配置**(`/etc/php/8.3/fpm/pool.d/www.conf`):
```ini
pm = dynamic
pm.max_children = 30        ; 4 GB 内存,按 ~50 MB/进程 + MySQL/Redis 预留
pm.start_servers = 5
pm.min_spare_servers = 5
pm.max_spare_servers = 15
pm.max_requests = 1000      ; 防内存泄漏,定期回收
request_terminate_timeout = 60
```

**php.ini 生产关键项**:
```ini
memory_limit = 256M                 ; 安装脚本检查此项
upload_max_filesize = 20M           ; 商品图上传
post_max_size = 25M
max_execution_time = 60
expose_php = Off                    ; 安全
display_errors = Off                ; 生产严禁打开
log_errors = On
error_log = /var/log/php8.3-fpm-error.log
opcache.enable = 1
opcache.memory_consumption = 192
opcache.interned_strings_buffer = 16
opcache.max_accelerated_files = 20000
opcache.validate_timestamps = 0     ; 生产关闭,部署时手动 opcache_reset
opcache.jit = tracing               ; PHP 8.3 JIT 对 ThinkPHP 有 5-10% 提升
opcache.jit_buffer_size = 64M
```

### 4. Web 服务器:Nginx

| 决策点 | 结论 | Why |
|--------|------|-----|
| 选型 | **Nginx 1.24+** | PHP 电商部署事实标准;静态资源直接由 Nginx 服务(`php/public/pc/`、`admin/`、`mobile/` 都是预编译产物),反代 PHP-FPM |
| 不选 | Apache | 占用内存高、配置繁琐、2026 年新建项目无优势 |
| 不选 | OpenResty / Tengine | 引入 Lua 生态复杂度,无必要 |
| HTTPS 终端 | Nginx | 云厂商 SLB 终结 TLS 也可以,但单机阶段 Nginx 直出 |

**关键 server 块要点**(详版放在部署 phase 的 PLAN):
- `root` 指向 `php/public/`(ThinkPHP 唯一对外入口)
- URL rewrite:`try_files $uri $uri/ /index.php?$query_string;`(ThinkPHP pathinfo 模式)
- `fastcgi_pass unix:/run/php/php8.3-fpm.sock;`(unix socket 比 127.0.0.1:9000 略快)
- 静态资源缓存头:`location ~* \.(js|css|png|jpg|webp|woff2)$ { expires 7d; }`
- **屏蔽敏感路径**:`location ~ ^/(install|runtime|config|vendor|.env|.git) { deny all; }` — 安装完成后**直接删除 `php/public/install/` 目录**,不要依赖 Nginx 拦截
- `client_max_body_size 25m;`(对齐 PHP `post_max_size`)

### 5. 数据库:MySQL 8.0

| 决策点 | 结论 | Why |
|--------|------|-----|
| 版本 | **MySQL 8.0.36+** | 5.7 已 EOL(2023-10),无安全补丁;阿里云/腾讯云 RDS 新建实例默认就是 8.0 |
| 部署形态 | **优先云 RDS**(阿里云 RDS MySQL 8.0 基础版 ¥100+/月),自建 MySQL 8.0 次之 | RDS 自带备份/监控/慢查询/只读实例,运维负担低;预算紧时同机自建也能跑 |
| 字符集 | `utf8mb4` + `utf8mb4_0900_ai_ci` | `.example.env` 默认 `utf8mb4`;8.0 默认 collation 比 5.7 的 `utf8mb4_general_ci` 更准确 |
| 不选 | MariaDB | ThinkPHP 在 MySQL 上测试最充分;MariaDB 与 MySQL 8.0 已有语法分歧 |
| 不选 | MySQL 5.7 | EOL |

**自建 MySQL 8.0 最小配置**(`/etc/mysql/conf.d/tigshop.cnf`):
```ini
[mysqld]
character_set_server = utf8mb4
collation_server = utf8mb4_0900_ai_ci
innodb_buffer_pool_size = 1G         # 4 GB 机器给 MySQL 1G
innodb_log_file_size = 256M
innodb_flush_log_at_trx_commit = 2   # 电商场景可接受 1s 数据丢失换性能
max_connections = 200
slow_query_log = 1
long_query_time = 1
```

**备份策略**:云 RDS 自动备份(保留 7 天)+ 每日 `mysqldump` 到 OSS(保留 30 天)。

### 6. 缓存与队列:Redis 7.2

| 决策点 | 结论 | Why |
|--------|------|-----|
| 版本 | **Redis 7.2.x(最新 patch)** | 当前生产稳定线;7.4/8.x 存在但 7.2 是云厂商广泛托管的基线版本 |
| 部署形态 | v1 单机同机部署即可;量大后切云 Redis | Tigshop 的缓存 + 队列 + JWT 黑名单都用 Redis,数据量小 |
| 持久化 | **必须开 AOF**:`appendonly yes` + `appendfsync everysec` | 队列数据不能因 Redis 重启丢;RDB 默认快照也保留 |
| 内存策略 | **不要** `allkeys-lru`(会误删队列 key);用 `noeviction` + 监控告警 | Tigshop 用同一实例承担 cache 和 queue,LRU 会驱逐未消费的任务 |
| 逻辑隔离 | 利用 `.env` 的 `REDIS_SELECT` 把 cache/queue 分到不同 DB(如 cache=0, queue=1) | 便于后续按需 FLUSHDB |
| 认证 | `requirepass <strong-password>` + bind 127.0.0.1 | 即使同机部署也加密码(防御深度) |
| 不选 | Redis 5.x/6.x | 已过最佳维护期 |

**最小配置**(`/etc/redis/redis.conf` 覆盖项):
```conf
bind 127.0.0.1
requirepass CHANGE_ME_LONG_RANDOM
appendonly yes
appendfsync everysec
maxmemory 512mb
maxmemory-policy noeviction
save 900 1
save 300 10
```

### 7. Node.js(仅构建机/CI 用,不进生产)

| 决策点 | 结论 | Why |
|--------|------|-----|
| 版本 | **Node 22 LTS (Jod),钉 22.12.0** | Tigshop 官方文档《Node.js 安装》明确 `nvm install 22.12.0`;Vite 5.4 + Uniapp 3.0.0-alpha 在此版本上验证过 |
| 不选 | Node 20 | 已 EOL(2026-04-30) |
| 不选 | Node 24(Active LTS) | Uniapp alpha 工具链可能在 Node 24 上触发警告/失败;不需要冒这个险 |
| 不选 | Node 26(Current) | 非 LTS,2026-10 才转 LTS |
| 包管理 | npm(仓库内置 `package-lock.json`)+ npmmirror 镜像 | 国内云服务器拉 npmjs.org 慢且不稳;Tigshop 文档明确推荐 `https://registry.npmmirror.com` |
| 安装方式 | nvm | 官方文档推荐;便于后续切版本 |

**构建产物去向**(重要 — 服务器上**不需要** Node):
- Admin SPA:`view/Tigshop-Admin/` 本地跑 `npm run build` → `admin-dist/` → 上传到 `php/public/admin/`
- H5:`view/Tigshop-Uniapp/` 本地跑 `npm run build:h5` → 上传到 `php/public/mobile/`
- 微信小程序:`npm run build:mp-weixin` → 微信开发者工具上传提审
- PC 前台:**源码不在本仓库**,使用 `php/public/pc/` 已编译产物(Nuxt3 SSR 输出,但此处当静态站用)

**部署工作流:** 构建在开发机/CI 完成 → 产物 rsync 到服务器 → 服务器只跑 PHP/MySQL/Redis/Nginx。这避免在生产服务器装 Node 带来额外攻击面与内存占用。

### 8. SSL/TLS 证书

| 方案 | 适用 | 推荐度 |
|------|------|--------|
| **云厂商免费 DV 证书**(阿里云/腾讯云,1 年期,可续) | 主站 + 后台同一域名 | ⭐⭐⭐⭐⭐ 首选,零成本,控制台一键签发,下载 Nginx 格式 |
| **acme.sh + Let's Encrypt**(90 天,自动续期) | 多二级域名(api./admin./m.) | ⭐⭐⭐⭐ 灵活,支持泛域名(DNS-01),国内访问 Let's Encrypt OCSP 偶尔抖动但可接受 |
| 付费 OV/EV | 品牌背书 | ⭐⭐ 首发不必要 |

**注意点:**
- 微信小程序、App 请求必须 HTTPS,且 TLS ≥ 1.2,证书链完整
- H5 若做公众号授权,域名需在公众号后台配置 JS 安全域名 + 网页授权域名
- 证书部署到 Nginx,`ssl_protocols TLSv1.2 TLSv1.3;` `ssl_ciphers HIGH:!aNULL:!MD5;`

### 9. 队列 worker 进程管理

Tigshop 的 `php/app/job/` 下有多类异步任务:`EmailJob / SmsJob / WechatJob / MiniProgramJob / PrintJob / order/*`。`config/queue.php` 默认 `QUEUE_DEFAULT=redis`。生产必须跑常驻 worker,否则邮件/短信/微信模板消息都不会发出。

**推荐:systemd unit(优于 Supervisor)**

| 方案 | 优势 | 劣势 | 结论 |
|------|------|------|------|
| **systemd** | 系统自带、无额外依赖、`systemctl` 统一管控、日志自动进 journald、开机自启一行 `enable` | 单元文件语法稍繁琐 | ✅ **首选** |
| Supervisor | 配置文件直观、Web UI(不建议开)、`superctl` 友好 | 需要额外安装、Python 依赖 | 备选(团队熟悉时可用) |
| nohup / & | 零依赖 | 进程死掉不会拉起 | ❌ 生产严禁 |
| PM2 | Node 生态熟悉 | 额外 Node 依赖、为 PHP 场景不顺手 | ❌ 不适合 |

**`/etc/systemd/system/tigshop-queue.service` 模板**:
```ini
[Unit]
Description=Tigshop queue worker
After=network.target redis-server.service mysql.service

[Service]
Type=simple
User=www-data
Group=www-data
WorkingDirectory=/var/www/fastshop/php
ExecStart=/usr/bin/php /var/www/fastshop/php/think queue:work --queue=default --sleep=3 --tries=3 --timeout=90
Restart=always
RestartSec=5
StandardOutput=append:/var/log/tigshop-queue.log
StandardError=append:/var/log/tigshop-queue-error.log

[Install]
WantedBy=multi-user.target
```

** worker 数量:** 单机 2 个 worker 起步(`tigshop-queue@1.service`、`tigshop-queue@2.service`,或用 systemd template)。订单高峰期再临时加。

**发布流程记得 `systemctl restart tigshop-queue`** —— PHP worker 会缓存代码,不重启就跑旧逻辑。

### 10. 定时任务(cron)

仓库内存在 `php/app/model/setting/Crons.php` 数据库驱动的计划任务模型,但**开源版的调度器接线不完整** — 未在 `route/` 或 `config/console.php` 中找到显式的 cron 调度入口。需要部署 phase 实测:

| 情形 | 应对 |
|------|------|
| 若依赖后台手动触发 | 接受现状,记录到 backlog |
| 若发现 `php think crons:run` 类命令 | 加 OS cron:`* * * * * www-data cd /var/www/fastshop/php && php think crons:run >> /var/log/tigshop-cron.log 2>&1` |
| 已确认的 CLI 命令 | `php think autoEndConversation`(客服会话自动结束)、`php think batchTranslation` —— 按需加 cron |

**部署阶段 action:** 翻 `php/app/adminapi/controller/setting/Crons.php` 和 `CronsService.php` 确认调度机制;若依赖外部触发,加一条每分钟执行的 curl 到内部端点。

### 11. 对象存储(必装)

Tigshop 已内置 `aliyuncs/oss-sdk-php ^2.6` 和 `qcloud/cos-sdk-v5 ^2.6`,**直接用云对象存储**,不要把商品图存本地:

| 决策 | 结论 |
|------|------|
| 推荐 | 与 ECS 同厂商的 OSS(阿里云 ECS → 阿里云 OSS,腾讯云 CVM → 腾讯云 COS),走内网 endpoint 免流量费 |
| 配置 | 后台"系统设置 → 存储设置"填 bucket/AK/SK;AK 用 RAM 子账号,只授权单个 bucket |
| 必做 | 开启 CDN 回源(阿里云 CDN / 腾讯云 CDN)绑定图片域名,且 CDN 域名也要 ICP 备案 + HTTPS |
| 避免 | 本地 `public/storage` 存商品图 —— 磁盘爆、备份难、无 CDN |

### 12. 环境与配置管理

| 项 | 做法 |
|----|------|
| `.env` 生成 | **不要**用 Web 安装向导写入(已知 SQL 注入 + 权限 0777 风险,见 CONCERNS.md);改为部署脚本渲染模板,文件权限 `0600`,属主 `www-data:www-data` |
| `JWT_SECRET` | 部署时 `openssl rand -hex 32` 生成,**不要**沿用 `.example.env` 里的硬编码值 |
| `APP_DEBUG` | 生产必须 `false`(`config/database.php` 默认依赖此值,缺省会开 SQL 日志) |
| `install.lock` | 安装完成后立即 `rm -rf php/public/install/`,并在 Nginx 加 deny 规则兜底 |
| `runtime/` 权限 | `chown -R www-data:www-data php/runtime php/public`,`chmod -R 750` |
| 密钥仓库 | 服务器密钥放阿里云 KMS 或本地 ansible-vault,**绝不入 git** |

### 13. 监控与告警(最小集)

| 层 | 工具 | 说明 |
|----|------|------|
| 云监控 | 阿里云云监控 / 腾讯云可观测平台 | CPU/内存/磁盘/带宽,免费 |
| 应用日志 | `php/runtime/log/` + logrotate | ThinkPHP 默认按天切分;logrotate 保留 14 天 |
| Nginx 日志 | 默认 access.log + logrotate | 配合 `goaccess` 做离线分析 |
| 队列积压 | 简单 shell 脚本查 `LLEN queue:default` + 云监控告警 | 超过 100 触发告警 |
| 站点可用性 | 云监控站点探测(免费) | 1 分钟粒度 HTTP 探活 |

### 14. CI/CD 与发布

| 决策 | 结论 |
|------|------|
| 构建位置 | 开发机或云效/GitHub Actions(国内网络出口选云效/阿里云) |
| 发布方式 | `rsync -avz --delete` 推静态产物 + `git pull` + `composer install --no-dev --optimize-autoloader`(若未来 vendor 不入库)+ `php think optimize` + `systemctl restart php8.3-fpm tigshop-queue` |
| 数据库迁移 | Tigshop 走安装器初始化,后续 schema 变更手动 SQL(项目无 migration 体系) |
| 回滚 | 保留最近 3 个 release 目录,symlink 切换 |

---

## Alternatives Considered(汇总)

| 类别 | 推荐 | 备选 | 不选理由 |
|------|------|------|----------|
| Web 服务器 | Nginx | Apache / OpenResty | Apache 内存占用高配置繁;OpenResty 无 Lua 需求 |
| PHP 运行模式 | PHP-FPM | Swoole (think-swoole) | 首发复杂度优先;Swoole 留作未来性能升级路径 |
| PHP 版本 | 8.3 | 8.2 / 8.4 | 8.2 进 security-only;8.4 扩展生态太新 |
| 数据库 | MySQL 8.0 | MySQL 5.7 / MariaDB / PostgreSQL | 5.7 EOL;MariaDB 兼容性风险;ThinkPHP 未官方支持 PG |
| 缓存/队列 | Redis 7.2 | Memcached / RabbitMQ | think-queue 默认 Redis 驱动;Memcached 无持久化;RabbitMQ 引入额外组件 |
| Node | 22 LTS | 20 / 24 / 26 | 20 EOL;24/26 Uniapp alpha 未验证 |
| 进程管理 | systemd | Supervisor / PM2 / nohup | systemd 原生无依赖;Supervisor 可用但非必要;PM2 不顺手;nohup 不可靠 |
| 对象存储 | 阿里云 OSS / 腾讯云 COS | 七牛 / 又拍云 / 本地 | 同云厂商内网免流;SDK 已内置;本地存储不可接受 |
| SSL | 云厂商免费证书 | Let's Encrypt / 付费 OV | 免费证书够用;LE 灵活但 OCSP 偶有抖动;OV 首发不必要 |
| 面板 | 无(纯 CLI) | 宝塔 / 1Panel / AMH | 面板是攻击面;CLI 可脚本化可复制 |
| OS | Ubuntu 22.04 LTS | Alibaba Cloud Linux 3 / Debian 12 / CentOS | Ubuntu 生态最全;CentOS 已 EOL |

---

## Installation(参考命令 — 部署 phase 的 PLAN.md 会细化)

```bash
# 1. 系统(Ubuntu 22.04)
apt update && apt upgrade -y
apt install -y nginx mysql-server redis-server git unzip curl \
  software-properties-common ufw fail2ban

# 2. PHP 8.3(ondrej ppa)
add-apt-repository ppa:ondrej/php
apt update
apt install -y php8.3-fpm php8.3-cli php8.3-mysql php8.3-redis \
  php8.3-gd php8.3-curl php8.3-bcmath php8.3-mbstring php8.3-xml \
  php8.3-zip php8.3-opcache php8.3-fileinfo

# 3. Composer(官方安装器,不要用 apt 版本)
curl -sS https://getcomposer.org/installer | php -- --install-dir=/usr/local/bin --filename=composer
composer config -g repos.packagist composer https://mirrors.aliyun.com/composer/

# 4. Node 22(仅开发机/CI 需要;生产服务器不装)
curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.39.7/install.sh | bash
nvm install 22.12.0
nvm alias default 22.12.0
npm config set registry https://registry.npmmirror.com

# 5. 防火墙
ufw allow 22 && ufw allow 80 && ufw allow 443 && ufw enable

# 6. MySQL 初始化(建库建账号,不要用 root)
mysql -e "CREATE DATABASE tigshop CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci; \
          CREATE USER 'tigshop'@'localhost' IDENTIFIED BY 'CHANGE_ME'; \
          GRANT ALL PRIVILEGES ON tigshop.* TO 'tigshop'@'localhost'; FLUSH PRIVILEGES;"

# 7. 代码部署
mkdir -p /var/www/fastshop && chown www-data:www-data /var/www/fastshop
# rsync 代码到 /var/www/fastshop/php
# 渲染 .env(JWT_SECRET 用 openssl rand -hex 32 生成)
# chown www-data:www-data .env && chmod 600 .env

# 8. 首次安装(在受控网络下完成,然后立即删除)
# 浏览器访问 https://<domain>/install 完成向导
rm -rf /var/www/fastshop/php/public/install
touch /var/www/fastshop/php/public/install.lock

# 9. 队列 worker(systemd)
systemctl enable --now tigshop-queue

# 10. OPcache 预热(可选)
curl https://<domain>/ > /dev/null
```

---

## 依赖版本钉版速查(写入 `.env` 与运维手册)

```
OS:              Ubuntu 22.04 LTS
Nginx:           1.24+
PHP:             8.3.x (FPM)
  extensions:    bcmath, curl, ctype, fileinfo, gd, json, mbstring,
                 mysql (pdo_mysql + mysqli), opcache, openssl, redis,
                 xml, zip
MySQL:           8.0.36+ (utf8mb4 / utf8mb4_0900_ai_ci)
Redis:           7.2.x (AOF everysec, noeviction, requirepass)
Composer:        2.x latest
Node(仅构建):  22.12.0 LTS (Jod),npm registry = npmmirror
进程管理:        systemd
SSL:             云厂商免费 DV 或 acme.sh + Let's Encrypt
对象存储:        阿里云 OSS / 腾讯云 COS(同云厂商)
```

---

## Confidence Assessment(置信度)

| 决策点 | 置信度 | 依据 |
|--------|--------|------|
| PHP ≥ 8.2 硬性要求 | **HIGH** | 安装脚本代码强制(`php/public/install/index.php:96`) |
| PHP 8.3 推荐(非 8.4) | **HIGH** | PHP 官方支持矩阵 + PECL 生态状态(WebSearch 交叉验证) |
| MySQL 8.0 必须(5.7 EOL) | **HIGH** | MySQL 官方 EOL 公告;云厂商默认 |
| Redis 7.2 + noeviction | **HIGH** | Redis 官方发布节奏;think-queue 语义要求 |
| Node 22.12.0 | **HIGH** | Tigshop 官方文档明确钉版 |
| Nginx + PHP-FPM(非 Swoole) | **HIGH** | ThinkPHP 官方默认部署方式;Tigshop swoole 为可选;运维复杂度对比 |
| 服务器规格 2C4G | **MEDIUM** | 经验估算,未实测 Tigshop 内存占用;上线后按监控调整 |
| systemd vs Supervisor | **MEDIUM** | 两者都成熟;选 systemd 因零依赖,但 Supervisor 同样可行 |
| Tigshop cron 机制 | **LOW** | `Crons` 模型存在但调度器接线未明 — **部署 phase 需实测** |
| PC 前台(Nuxt3 产物)运行要求 | **MEDIUM** | 目录中有 `200.html` 表明是 SPA fallback 的 SSR 静态导出;若实际是 true SSR 则需 Node runtime — **部署 phase 需验证** |

---

## Gaps to Address(移交后续 phase)

1. **Tigshop 计划任务触发机制** — `Crons` 模型存在但 dispatcher 未在 `config/console.php` / `route/` 中找到。部署 phase 需阅读 `CronsService.php` 确认是否依赖外部触发,若是则需配 OS cron 或 HTTP 定时打内部端点。
2. **PC 前台运行模式** — `php/public/pc/` 是 Nuxt3 构建产物,需确认是纯静态(可直接由 Nginx 服务)还是需要 Node runtime 做 SSR。看 `_nuxt/` 目录里是否有 `server` 入口;若是 true SSR,要么切静态导出要么加一个 Node 进程(会影响到服务器是否装 Node 的决策)。
3. **Swoole 升级路径** — 当前推荐 PHP-FPM;若未来 QPS 成为瓶颈,评估 `php think swoole` 启动模式,需要额外安装 `php8.3-swoole` 并改 Nginx 反代配置。首个 milestone 不做。
4. **微信支付商户号对接配置** — `w7corp/easywechat 6.7` 已内置,但商户号 mchid/APIv3 key/证书需部署阶段按微信支付后台实际值配置,且微信支付回调对 HTTPS + 域名白名单有要求。
5. ** vendor 入库问题** — 仓库当前把 `php/vendor/` 直接提交(306 MB)。建议部署 phase 决定是否切换为 `composer install` 构建期拉取(配合阿里云 Composer 镜像),并把 vendor 加入 `.gitignore`。

---

## Sources

**官方/权威来源(Context7 + 项目内代码,HIGH/MEDIUM):**
- ThinkPHP 8 framework README + composer.json (via Context7 `/top-think/framework`) — PHP >= 8.0 框架级要求
- Tigshop 安装向导 `php/public/install/index.php:96-98` — PHP >= 8.2 硬性拦截
- Tigshop 安装向导扩展自检 — bcmath/curl/gd/mysqli/openssl/redis/PDO/json/session
- Tigshop `.example.env` — MySQL/Redis 配置项
- Tigshop `config/queue.php` — think-queue Redis 连接
- Tigshop `config/swoole.php` — Swoole 可选启用
- Swoole 官方文档(via Context7 `/swoole/docs`)— Swoole 5.x 为活跃分支、协程配置建议
- Tigshop 离线开发文档 `docs/www.tigshop.com/course/tigshopkf/757261224672535953.html` — Node 22.12.0 官方钉版
- Tigshop 离线开发文档 `docs/www.tigshop.com/course/tigshopkf/277213672739792148.html` — `npm run build` → `admin-dist/`

**Web 搜索(WebSearch,LOW — 已交叉验证):**
- [PHP: Supported Versions](https://www.php.net/supported-versions.php) — 8.2 security-only 到 2026-12,8.3/8.4 active
- [PHP Benchmarks: 8.4 vs 8.3](https://tideways.com/profiler/blog/php-benchmarks-8-4-performance-is-steady-compared-to-8-3-and-8-2) — 8.4 生产就绪信号
- [MySQL 5.7 vs 8.0 differences](https://oneuptime.com/blog/post/2026-03-31-mysql-5-7-vs-8-0-key-feature-differences/view) — 5.7 EOL 2023-10
- [Upgrading from MySQL 5.7 to 8.0 (Tencent Cloud)](https://intl.cloud.tencent.com/ko/document/product/236/57594) — 云厂商推荐
- [Node 22 vs Node 24 in 2026](https://www.pkgpulse.com/guides/nodejs-22-vs-nodejs-24-2026) — Node 22 maintenance LTS 至 2027-04
- [Node.js EOL dates](https://www.herodevs.com/blog-posts/node-js-end-of-life-dates-you-should-be-aware-of) — Node 20 已 EOL
- [Managing PHP Worker Processes: Supervisor vs Systemd](https://medium.com/@annxsa/managing-php-worker-processes-on-linux-supervisor-vs-systemd-5781e07263ed) — systemd 现代化路径
- [Managing Laravel Queues with systemd](https://dev.to/abdielwilsn/managing-laravel-queues-with-systemd-instead-of-supervisor-1i2a) — systemd 单元模板参考

---

*Researched by GSD project researcher — 2026-09-19. Feeds roadmap creation; do not edit manually without re-running research.*
