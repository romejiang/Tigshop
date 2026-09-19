# Phase 2: 服务器 Docker 化部署 - Pattern Map

**Mapped:** 2026-09-19
**Files analyzed:** 17（14 新建 + 3 修改）
**Analogs found:** 6 / 17（本阶段为部署/运维阶段，多数交付物是 `scripts/` 下的新 shell 脚本，仓库内无同类资产，模式来源为 02-RESEARCH.md Code Examples C-4..C-7 + D-00 质量要求）

> 本阶段**零 PHP/Vue 源码改动**。所有模式均取自 Phase 1 已验证的 Docker 资产（本会话逐一精读并确认 git-tracked），或 02-RESEARCH.md 中已 VERIFIED 的代码示例。所有类比文件均为仓库根 tracked 文件，无 `.gsd/capabilities` 镜像路径问题。

## File Classification

| New/Modified File | Role | Data Flow | Closest Analog | Match Quality |
|-------------------|------|-----------|----------------|---------------|
| `docker-compose.prod.yml` （新建） | config (orchestration) | declarative-infra | `docker-compose.yml` + `docker-compose.override.yml` | exact（同文件族） |
| `docker/nginx/prod.conf` （新建） | config (nginx vhost) | request-response (fastcgi 反代） | `docker/nginx/default.conf` | exact |
| `docker/php/zz-prod.ini` （新建） | config (php.ini) | declarative-infra | `docker/php/zz-dev.ini` | exact |
| `docker/php/Dockerfile` （**修改**第 11 行） | config (image build) | batch （构建期） | 自身（当前状态） | exact |
| `view/Tigshop-Admin/.env.production` （**修改**） | config (frontend env) | build-time 注入 | 自身（内容受权限保护未读，目标值见 CONTEXT.md） | exact |
| `view/Tigshop-Uniapp/.env.production` （**修改**） | config (frontend env) | build-time 注入 | 自身（同上） | exact |
| `scripts/README.md` （新建） | docs (runbook) | — | 无 | none → RESEARCH.md 全文即手册素材 |
| `scripts/lib/preflight.sh` （新建） | utility (shell) | batch | 无 | none → D-00 + RESEARCH §Environment Availability |
| `scripts/push-code.sh` （新建，本机） | utility (shell) | file-I/O (rsync) | 无 | none → RESEARCH C-6 |
| `scripts/build-admin.sh` （新建，本机） | utility (shell) | batch (vite build) | 无 | none → RESEARCH C-5 上半段 |
| `scripts/build-h5.sh` （新建，本机） | utility (shell) | batch (uni build) | 无 | none → RESEARCH C-5 上半段 |
| `scripts/oss-upload.sh` （新建，本机） | utility (shell) | file-I/O (ossutil64 cp) | 无 | none → RESEARCH C-5 中段 |
| `scripts/cdn-refresh.sh` （新建，本机） | utility (shell) | request-response (aliyun CLI) | 无 | none → RESEARCH C-5 末段 |
| `scripts/server/00-preflight.sh` （新建，服务器） | utility (shell) | batch （探测） | 无 | none → RESEARCH §Environment Availability + O2 |
| `scripts/server/10-up.sh` （新建，服务器） | utility (shell) | batch (compose 编排） | 无 | none → RESEARCH Pattern 1 + Pitfall P-01 |
| `scripts/server/20-install.sh` （新建，服务器） | utility (shell) | request-response (curl 驱动向导） | 无 | none → RESEARCH C-4 |
| `scripts/server/30-verify.sh` （新建，服务器） | utility (shell) | batch （探针/日志抽查） | 无 | none → RESEARCH C-7 + Pattern 5 验证法 |

**仓库内仅有的两个 tracked `.sh` 是 vendor 第三方文件（`php/vendor/alipaysdk/.../git_push.sh`、`php/vendor/aliyuncs/.../build-phar.sh`），不是项目模式，禁止作为类比引用。**

## Pattern Assignments

### `docker-compose.prod.yml`（新建，config/orchestration）

**Analog:** `docker-compose.yml`（base，53 行，全文精读）+ `docker-compose.override.yml`（28 行，全文精读）

**头注释模式**（`docker-compose.yml:1-3`，所有 Phase 1 资产统一格式——新文件照抄此格式，改"Phase 2 新增资产"）：
```yaml
# FastShop 后端全栈 base 编排（Phase 1 新增资产；环境无关，Phase 2 生产部署复用）
# 本地开发项（bind mount、dev ini、宿主端口）一律放 docker-compose.override.yml
# 依据：.planning/phases/01-mac-docker/01-RESEARCH.md Code Examples §1 + 01-SKELETON.md 决策表
```

**base 服务骨架**（`docker-compose.yml:4-53`，prod 文件只写**增量**，以下结构继承不复制——但 planner 需知道每个服务在 base 里已有什么）：
- `nginx`（5-8 行）：`image: nginx:1.27-alpine` + `depends_on: php`——base 无 ports/volumes
- `php`（10-16 行）：`build: ./docker/php`，depends_on mysql(healthy)/redis(started)
- `queue`（18-26 行）：同 build，`command: php /var/www/html/think queue:listen`、`restart: unless-stopped` 已在 base
- `mysql`（28-44 行）：`image: mysql:8.0`、`MYSQL_DATABASE: tigshop`、`MYSQL_USER: tigshop`、utf8mb4 command、healthcheck、named volume
- `redis`（46-49 行）：`image: redis:7.2-alpine` + volume，**无 command/认证**

**override 分层模式**（`docker-compose.override.yml:5-28`——prod 文件的角色等价物：放环境特有项）：
```yaml
  nginx:
    ports:
      - "${HTTP_PORT:-8080}:80"
    volumes:
      - ./php:/var/www/html
      - ./docker/nginx/default.conf:/etc/nginx/conf.d/default.conf:ro
  mysql:
    ports:
      - "127.0.0.1:${MYSQL_PORT:-3307}:3306"
```

**生产增量必须满足的修复项（逐条落点）：**

| 修复项 | 来源 | 落点写法 |
|--------|------|----------|
| **IN-01 / T-01**：去掉弱口令缺省回退 | base 31 行 `${DB_ROOT_PASSWORD:-root123456}`、34 行 `${DB_PASSWORD:-tigshop123456}` | prod 覆盖为 `${DB_ROOT_PASSWORD:?必须设置 DB_ROOT_PASSWORD}`、`${DB_PASSWORD:?...}`（Compose v2 支持 `:?` 语法，未注入即拒绝启动） |
| **IN-03 / T-05**：Redis requirepass | base 46-49 行 redis 无 command | prod 加 `command: ["redis-server", "--requirepass", "${REDIS_PASSWORD:?...}"]` |
| **D-04/D-19**：端口收口 | override 的 mysql 3307/redis 6380/全网卡 8080 | prod **仅** nginx 有 `127.0.0.1:${HTTP_PORT:-8080}:80`；mysql/redis **零 ports** |
| **D-03 隔离**：独立 project | — | 脚本内钉 `COMPOSE_PROJECT_NAME=fastshop` 或 `-p fastshop` |
| bind mount 路径 | override 用 `./php` 相对路径 | prod 用 `${DEPLOY_ROOT}/php` 绝对路径占位（服务器 rsync 目标） |
| conf/ini 挂载 | override 挂 default.conf + zz-dev.ini | prod 挂 `prod.conf` + `zz-prod.ini`（zz-dev.ini **不进生产**） |

**完整骨架直接出自 02-RESEARCH.md Pattern 1（309-341 行）**——planner 可直接引用该段为 plan action 的代码基底。**最高危陷阱 P-01**：服务器上任何不带 `-f` 的 `docker compose` 命令会自动合并随 rsync 上去的 `docker-compose.override.yml`（本地端口/bind mount 被套用）；所有服务器 compose 命令必须钉死 `docker compose -f docker-compose.yml -f docker-compose.prod.yml`。

---

### `docker/nginx/prod.conf`（新建，config/nginx vhost，request-response）

**Analog:** `docker/nginx/default.conf`（46 行，全文精读）——生产配置是它的**定向改造**而非新写。

**保留部分**（`default.conf:5-10`，server 块头原样保留）：
```nginx
server {
    listen 80;
    server_name _;
    root /var/www/html/public;          # 与 php 容器挂载路径一致
    index index.php index.html;
    client_max_body_size 25m;
```

**删除部分**（前端全走 OSS，CONTEXT code_context 既定）：
- 12-27 行：四个前端静态 location（`/`→pc、`/admin`、`/mobile`、`/static`）全删
- 34-37 行：txt 静态 location 删

**改造部分①——API 正则锚定**（D-03 / deferred-items D-03 / REVIEW WR-03 / SECURITY T-08）：

现状（`default.conf:28-33`）：
```nginx
    # 接口访问（安装向导的 XHR /api/install/index 也经此入口）
    location ~ ^/(api|adminapi|im) {
        if (!-e $request_filename) {
            rewrite ^(.*)$ /index.php?s=$1 last; break;
        }
    }
```
生产改为：`location ~ ^/(api|adminapi|im)(/|$)`（锚定结尾，`/img/...` 不再被误吞）；行尾 `break;` 删除（**IN-05**：`last` 后的 `break` 是死代码）。

**改造部分②——PHP 执行收口**（IN-02 / SECURITY T-04，upload-RCE 末环）：

现状（`default.conf:38-45`，全 docroot `.php` 可执行）：
```nginx
    location ~ \.php$ {
        fastcgi_pass php:9000;
        fastcgi_index index.php;
        include fastcgi_params;
        fastcgi_param SCRIPT_FILENAME $document_root$fastcgi_script_name;
        fastcgi_param PATH_INFO $fastcgi_path_info;
    }
```
生产改为仅 `location = /index.php` 走 fastcgi（fastcgi 块体保留不变），外加 `location ^~ /install { return 404; }`（**D-17** 屏蔽安装向导，`^~` 前缀优先于正则）与 `location /storage/ { try_files $uri =404; }`（用户上传文件仍需可达）。docroot 其余 `.php` 永不执行。

**改造部分③——CORS 双源白名单**（D-11，部署层实现不改源码）：

关键事实（02-RESEARCH.md 本会话精读 VERIFIED）：`php/app/middleware.php:11` 全局注册 `AllowCrossDomain`，`php/app/middleware/AllowCrossDomain.php:41-59` 硬编码 `Access-Control-Allow-Origin: *` 且 OPTIONS 短路返 200。因此**只 add_header 会产生双 ACAO 头**（Pitfall P-02），必须在 fastcgi location 内先屏蔽：
```nginx
        fastcgi_hide_header Access-Control-Allow-Origin;
        fastcgi_hide_header Access-Control-Allow-Credentials;
        fastcgi_hide_header Access-Control-Allow-Methods;
        fastcgi_hide_header Access-Control-Allow-Headers;
        fastcgi_hide_header Access-Control-Max-Age;
```
再由 server 层 `map $http_origin` 白名单（`https://h5.shop.everythingisnumber.cn`、`https://admin.shop.everythingisnumber.cn`）签发。**完整生产配置骨架直接出自 02-RESEARCH.md Code Example C-1（478-548 行）**，含 OPTIONS nginx 层短路 204 写法与 `always` 修饰符说明（非 2xx 响应也带 CORS 头）。

**禁加项**（`default.conf:4` 注释既有红线，生产继承）：禁加 `/ws` WebSocket 块（开源版无 IM 应用）；禁加宝塔式 js/css/图片静态转发。

---

### `docker/php/zz-prod.ini`（新建，config/php.ini）

**Analog:** `docker/php/zz-dev.ini`（8 行，全文精读）

**Analog 全文**（`zz-dev.ini:1-8`）：
```ini
; FastShop 本地开发 PHP 参数（Phase 1 新增资产）
; 依据：.planning/phases/01-mac-docker/01-RESEARCH.md Pattern 3
; revalidate_freq=0 = 每次请求都检查时间戳，改码刷新立即生效（DEV-02），同时保留 OPcache 加速
opcache.validate_timestamps = 1
opcache.revalidate_freq = 0
memory_limit = 256M
upload_max_filesize = 20M
post_max_size = 25M
```

**生产差异点**：
- `opcache.validate_timestamps = 0`、**删掉** `revalidate_freq`（生产不查时间戳；代码变更靠 rsync 后 `restart php queue` 生效，写入手册——RESEARCH C-7 末行）
- 新增 `opcache.memory_consumption = 128`、`opcache.max_accelerated_files = 10000`
- 新增加固三行：`expose_php = Off`、`display_errors = Off`、`log_errors = On`
- `memory_limit 256M` / `upload_max_filesize 20M` / `post_max_size 25M` 原样保留（与 nginx `client_max_body_size 25m` 对齐的注释习惯保留）

**完整文件内容直接出自 02-RESEARCH.md Code Example C-3（559-575 行）**。注意：opcache 扩展随 `php:8.3-fpm` 官方镜像默认启用（01-REVIEW 裁决 WR-01 误报已证伪），不要在 Dockerfile 里再补 `docker-php-ext-install opcache`，也不要补 mbstring/curl（CR-01/CR-02 同证伪——官方镜像内置）。

---

### `docker/php/Dockerfile`（**修改**，config/image build）

**Analog:** 自身（15 行，全文精读）。唯一改动 = 第 11 行。

**现状**（`Dockerfile:4-15`）：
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
```

**改动**（D-02 / deferred-items D-02 / REVIEW WR-02 / SECURITY T-06）：
```dockerfile
    && pecl install redis-6.3.0 \
```
版本号取 **6.3.0** 而非 deferred-items 里的 6.1.0——02-RESEARCH.md Standard Stack 已实测本机运行中镜像 `phpversion("redis")` = 6.3.0（PECL 当前版，经 Phase 1 全部 UAT 与 PHP 8.3 兼容验证），并在注释注明升级策略。

**红线保留**（`Dockerfile:1-3` 头注释）：严禁镜像内 `COPY php/` 源码或 `composer install`——vendor 随仓库提交，bind mount 进容器。**IN-04**（基础镜像 minor tag 漂移）Phase 1 已裁决 accept，本阶段维持不动 `FROM php:8.3-fpm`。

---

### `view/Tigshop-Admin/.env.production` 与 `view/Tigshop-Uniapp/.env.production`（**修改**，config/frontend env）

**Analog:** 文件自身（均已确认 git-tracked）。**内容未读**——本地权限策略拦截了 Read/Bash 读取（符合 CLAUDE.md secret-handling policy："contents not inspected - follow secret-handling policy"）。planner/executor 执行时需用户配合或在 GSD 流程内以有权限的方式修改。

**目标值**（CONTEXT.md code_context 110-112 行既定事实，无需读文件即知终态）：
```dotenv
# view/Tigshop-Admin/.env.production
VITE_REQUEST_URL_PREFIX=/adminapi
VITE_BASE_URL=https://api.shop.everythingisnumber.cn
```
```dotenv
# view/Tigshop-Uniapp/.env.production
VITE_API_URL=https://api.shop.everythingisnumber.cn
VITE_API_PREFIX=/api/
```

**约定**：Vite 仅暴露 `VITE_` 前缀变量到构建产物；两前端 `strict: true` 但 env 文件无类型问题。构建命令见 RESEARCH C-5（`npm ci && npm run build` → `admin-dist/`；`npm ci && npm run build:h5` → `dist/build/h5/`）。

---

### `scripts/` 全部 11 个文件（新建，utility/shell + docs）

**Analog:** 无仓库内类比（见分类表说明）。**模式来源 = 02-RESEARCH.md Code Examples C-4/C-5/C-6/C-7 + D-00 脚本质量要求**（CONTEXT.md 23-27 行）。以下骨架为**推导模式**（非从现有文件复制），planner 应将其作为每个脚本文件的头模板：

```bash
#!/usr/bin/env bash
# FastShop <用途一句话>（Phase 2 新增资产）
# 依据：.planning/phases/02-docker/02-RESEARCH.md <对应 Code Example> + CONTEXT.md D-00
# 执行位置：【本机 Mac】或【服务器】；幂等：可重复执行；回滚：<一句话>
set -euo pipefail

# --- 必需变量（D-00：脚本进 public 仓库，密钥/IP/密码一律占位，不写死） ---
: "${SERVER_HOST:?必须设置 SERVER_HOST}"   # 按需取舍

# --- 前置检查（环境/依赖不满足即拒绝执行） ---
command -v rsync >/dev/null || { echo "缺少 rsync"; exit 1; }

# --- 主逻辑 ---

# --- 验证（每步附"怎么确认成功"） ---
```

**逐脚本代码基底映射**（planner 直接从 RESEARCH.md 对应段落取代码）：

| 脚本 | RESEARCH.md 代码基底 | 关键约束 |
|------|---------------------|----------|
| `push-code.sh` | C-6（631-645 行，rsync 排除清单逐条注释） | **P-07**：首版**不带 `--delete`**；排除 `.env*`/`install.lock`/`runtime/`/`public/storage/`；`--dry-run` 写入手册；前置 ssh 探测 rsync+docker |
| `build-admin.sh` | C-5 上半段（614 行） | `npm ci && npm run build`，产物 `admin-dist/`；前置检查 node/npm |
| `build-h5.sh` | C-5 上半段（616 行） | `npm ci && npm run build:h5`，产物 `dist/build/h5/` |
| `oss-upload.sh` | C-5 中段（619-620 行） | `ossutil64 cp -r -u -f`；**v1 无 `--profile`**（State of the Art 表，勿照抄 2.0 文档）；凭证走默认 `~/.ossutilconfig`；命令内零密钥（D-15） |
| `cdn-refresh.sh` | C-5 末段（623-627 行） | `aliyun cdn RefreshObjectCaches --profile everything --region cn-beijing --ObjectType Directory`；两域名各刷一次（D-16） |
| `server/00-preflight.sh` | §Environment Availability 表（673-688 行）+ Open Question O2 | 探测 docker/compose 版本、磁盘、8080 空闲、rsync（缺则提示 `dnf install -y rsync`）、Caddy 配置路径与 reload 方式（`systemctl status caddy` / `ps -o args= -C caddy`） |
| `server/10-up.sh` | Pattern 1（296-306 行）+ C-7 | **P-01**：钉死 `-f docker-compose.yml -f docker-compose.prod.yml`；前置 `config \| grep 3307` 应为空校验 override 未混入；`--env-file` 或 shell export 提供 `DB_*`/`REDIS_PASSWORD` |
| `server/20-install.sh` | **C-4（578-607 行，可直接作主体）** | step1→2→3 curl 驱动；`dbname` 必须 `tigshop`（P-03 上游 str_replace bug）；`redispwd` 必填且 = `REDIS_PASSWORD`（P-08）；完成后校验 `install.lock` 存在 + `grep "^PASSWORD =.\+" php/.env` + `grep "^DEBUG = false" php/.env`（D-17 双保险）；`dbhost=mysql`、`redishost=redis`（compose 服务名） |
| `server/30-verify.sh` | C-7（649-657 行）+ Pattern 5 验证法（377-378 行） | 容器状态、API 探针（`curl -sI .../api/install/index?step=1` 装后应 404）、队列消费观察、订单状态 SQL 抽查 |
| `README.md` | RESEARCH 全文即素材 | D-00 手册格式：每步 = 命令 + 预期输出 + 验证方法 + 回滚；首屏 P-01 警告；P-06 顺序钉死（先 DNS A 记录生效 → `dig` 验证 → 再改 Caddyfile reload）；P-05 CDN 证书季度续期步骤；P-09 OSS 托管四项配置核对 |
| `lib/preflight.sh` | 推导（被各脚本 source） | 公共函数：`require_var`、`require_cmd`、Caddy 探测、compose 双文件别名 `CF="docker compose -f docker-compose.yml -f docker-compose.prod.yml"`（C-7 首行写法） |

**仓库外交付物（不进 git，手册说明）**：
- **Caddyfile 追加段**（宿主机，唯一宿主机改动点）：`api.shop.everythingisnumber.cn { reverse_proxy 127.0.0.1:8080 }`（RESEARCH C-2，552-557 行；自动 HTTPS + HTTP→HTTPS 跳转；`caddy reload --config <路径>` 零停机生效）
- **服务器 compose env 文件**：`DB_ROOT_PASSWORD`/`DB_PASSWORD`/`REDIS_PASSWORD`/`DEPLOY_ROOT`/`HTTP_PORT`，不入 git
- **`php/.env`**：安装向导生成（模板 = `php/.example.env`，已精读：`[APP]DEBUG = false` 天然满足 D-17；`[REDIS]SELECT = 1` 与向导 `redisselect=1` 对齐）
- **OSS 静态网站托管四项**（控制台一次性，D-00 手工）：默认首页 index.html、默认 404 页 index.html、**错误文档响应码 200**（P-09）、子目录首页不开通

## Shared Patterns

### 头注释约定（所有新建 config/ini/conf/Dockerfile）
**Source:** `docker-compose.yml:1-3`、`docker/nginx/default.conf:1-4`、`docker/php/Dockerfile:1-3`、`docker/php/zz-dev.ini:1-3`
**Apply to:** `docker-compose.prod.yml`、`docker/nginx/prod.conf`、`docker/php/zz-prod.ini`、所有 `scripts/*.sh`
```text
# FastShop <一句话用途>（Phase 2 新增资产）
# 依据：.planning/phases/02-docker/02-CONTEXT.md <决策号> + 02-RESEARCH.md <章节>
```
Phase 1 全部 5 个资产均为"用途 + 阶段标注 + 依据引用"三段式；Phase 2 文件沿用，依据引用到具体决策号（D-XX）与评审/延期项（IN-XX/D-XX）。

### Base/Override 分层与显式 `-f`（compose 操作）
**Source:** `docker-compose.yml`（环境无关 base）+ `docker-compose.override.yml`（本地特有项）+ 02-RESEARCH.md Pattern 1 / Pitfall P-01
**Apply to:** `docker-compose.prod.yml`、`scripts/server/10-up.sh`、`scripts/server/30-verify.sh`、`scripts/README.md`
```bash
CF="docker compose -f docker-compose.yml -f docker-compose.prod.yml"   # 钉死双文件（P-01）
```
环境无关项留 base；生产特有项（必需环境变量、requirepass、回环端口、prod conf/ini、restart）进 prod.yml；**服务器永不裸跑 `docker compose`**。多 `-f` 按序合并：ports 拼接、environment 按名后者赢、单值字段后者替换；显式 `-f` 关闭 override 自动发现。

### 密钥与敏感信息不落 git（D-00/D-15/D-16 红线）
**Source:** `docker-compose.yml:31,34` 的 `${VAR:-default}` 反例（IN-01 要修掉）+ CONTEXT.md D-00/D-15 + 01-SECURITY.md T-09（`.env`/`install.lock` 已 gitignored）
**Apply to:** 所有 `scripts/*.sh`、`docker-compose.prod.yml`、`scripts/README.md`
- 脚本/compose 中只出现 `${VAR:?msg}` 占位与 `~/.ossutilconfig`、`--profile everything` 这类**引用**凭证文件的形式
- rsync 排除清单必须含 `--exclude='.env*' --exclude='/php/.env' --exclude='/php/install.lock'`（RESEARCH C-6）
- CONTEXT open_items 建议：部署完成后轮换曾明文出现的 AccessKey（写入手册末尾）

### 生产加固修复矩阵（本阶段验收的锚点）
**Source:** `deferred-items.md` D-02/D-03 + `01-REVIEW.md` IN-01/IN-02/IN-03/IN-05 + `01-SECURITY.md` T-01/T-04/T-05/T-06/T-08
**Apply to:** 三个 docker 配置文件 + `20-install.sh`，每个 plan 的验收标准应引用对应编号：

| 编号 | 内容 | 落点文件 |
|------|------|----------|
| D-02 / WR-02 / T-06 | `pecl install redis` 锁版本 → `redis-6.3.0` | `docker/php/Dockerfile:11` |
| D-03 / WR-03 / T-08 | API 正则锚定 `^/(api\|adminapi\|im)(/\|$)` | `docker/nginx/prod.conf` |
| IN-05 | 删 `rewrite ... last; break;` 死代码 `break` | `docker/nginx/prod.conf` |
| IN-02 / T-04 | PHP 执行收口 `location = /index.php` | `docker/nginx/prod.conf` |
| D-17 | install.lock + nginx `^~ /install` 404 + `DEBUG = false` 校验 | `docker/nginx/prod.conf` + `scripts/server/20-install.sh` |
| IN-01 / T-01 | DB 口令 `${VAR:?}` 无缺省回退 | `docker-compose.prod.yml` |
| IN-03 / T-05 | Redis `requirepass` | `docker-compose.prod.yml` |
| D-19 | MySQL/Redis 零宿主端口绑定 | `docker-compose.prod.yml` |
| IN-04 / T-07 | 镜像 minor tag 漂移 | **不修**（Phase 1 已 accept，维持） |

## No Analog Found

| File | Role | Data Flow | Reason |
|------|------|-----------|--------|
| `scripts/README.md` | docs | — | 仓库内无部署手册类文档（`.planning/` 为流程产物，非交付手册）；用 RESEARCH.md 全文 + D-00 手册格式要求 |
| `scripts/lib/preflight.sh` | utility (shell) | batch | 仓库无项目级 shell 脚本（仅 vendor 第三方 .sh，不作模式） |
| `scripts/push-code.sh` | utility (shell) | file-I/O | 同上；代码基底 = RESEARCH C-6 |
| `scripts/build-admin.sh` / `build-h5.sh` | utility (shell) | batch | 同上；代码基底 = RESEARCH C-5 上半段 |
| `scripts/oss-upload.sh` | utility (shell) | file-I/O | 同上；代码基底 = RESEARCH C-5 中段（ossutil64 v1 语法已本机实测） |
| `scripts/cdn-refresh.sh` | utility (shell) | request-response | 同上；代码基底 = RESEARCH C-5 末段（aliyun CLI 参数已本机实测） |
| `scripts/server/00-preflight.sh` | utility (shell) | batch | 同上；探测项清单 = RESEARCH §Environment Availability + O2 |
| `scripts/server/10-up.sh` | utility (shell) | batch | 同上；核心约束 = RESEARCH Pattern 1 + P-01 |
| `scripts/server/20-install.sh` | utility (shell) | request-response | 同上；**RESEARCH C-4 近乎完整脚本可直接作主体**（向导参数逐字 VERIFIED 自 `php/public/install/index.php:363-397`） |
| `scripts/server/30-verify.sh` | utility (shell) | batch | 同上；代码基底 = RESEARCH C-7 + Pattern 5 验证闭环 |

## Metadata

**Analog search scope:** 仓库根 `docker-compose*.yml`、`docker/nginx/`、`docker/php/`、`php/.example.env`、前端 `.env.production`（tracking 状态）、`scripts/`、`git ls-files '*.sh'`、`.planning/phases/01-mac-docker/`（deferred-items.md、01-REVIEW.md、01-SECURITY.md 威胁表）
**Files scanned:** 8 个类比/参照文件全文精读（docker-compose.yml、docker-compose.override.yml、docker/nginx/default.conf、docker/php/Dockerfile、docker/php/zz-dev.ini、php/.example.env、deferred-items.md、01-REVIEW.md）+ 01-SECURITY.md 威胁表摘录 + scripts/ 目录探查
**Tracked-source gate:** 全部类比文件经 `git ls-files --error-unmatch` 确认为 tracked；两个前端 `.env.production` tracked 但内容受权限保护未读（目标值已由 CONTEXT.md 提供）；`scripts/` 目录已存在但为空、无 tracked 内容；无 `.gsd/capabilities` 镜像路径引用
**Pattern extraction date:** 2026-09-19
