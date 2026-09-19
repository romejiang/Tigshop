# Phase 1: 本地 Mac Docker 开发环境 - Research

**Researched:** 2026-09-19
**Domain:** Docker Compose 本地开发环境（Nginx + PHP-FPM 8.3 + MySQL 8.0 + Redis 7.2）+ 前端 Vite/Uniapp dev server
**Confidence:** HIGH（核心路由链、安装向导检测、镜像可用性、挂载可写性均已在本机 Docker 中实测）

<user_constraints>
## User Constraints（本阶段无 CONTEXT.md — 以下来自 PROJECT.md / REQUIREMENTS.md / 任务简报，逐字保留）

### Locked Decisions（锁定决策 — 研究不得推荐替代方案）
- **源码冻结**：不修改 Tigshop 源代码 — 保持与上游同步能力，这是最高优先级约束（PROJECT.md）
- **Docker 全覆盖**：本地与服务器所有组件（含 MySQL/Redis）都运行在 Docker 中 — 服务器还有其他程序，必须环境隔离（PROJECT.md）
- **Tech stack**：PHP 版（ThinkPHP 8）— 不考虑 Java 版（PROJECT.md）
- **Licensing**：Apache-2.0，"Powered by Tigshop" 版权标识保留（PROJECT.md）
- 所有定制只能发生在**新增的 docker-compose.yml、新增 Dockerfile、由 .example.env 复制生成的 .env、以及挂载/端口层面**（任务简报）
- 官方 PHP版-Docker部署(BETA) 文档如提供现成 docker 配置，**优先评估复用/参考，不要另起炉灶**（任务简报）
- 以官方安装部署教程为部署的**首要参考依据**，离线镜像在 `docs/www.tigshop.com/course/tigshop-php/`（任务简报）
- v1 = 本地开发环境 + 服务器部署。全部为环境/配置类工作，不修改任何 Tigshop 源代码（REQUIREMENTS.md）

### Claude's Discretion（研究后给出建议的自由区）
- 前端 dev server 放容器还是 Mac 本机 — 本研究给出明确建议：**Mac 本机**（见 Summary 与 Architecture Patterns）
- 本地端口映射、compose 服务拆分粒度、队列 worker 是否常驻

### Deferred Ideas（OUT OF SCOPE，本阶段不研究）
- 微信支付对接（PAY-01）、小程序发布提审（MP-01）、OSS/CDN（OPS-01）、备份监控（OPS-02）— v2
- HTTPS/域名、install 目录删除与 Nginx 屏蔽、APP_DEBUG=false 收口 — Phase 2（DEPLOY-*）
- Swoole、多商户/Pro 功能、APP 打包、短信、多语言
</user_constraints>

<phase_requirements>
## Phase Requirements

| ID | Description | Research Support |
|----|-------------|------------------|
| DEV-01 | docker-compose 一键启动 Nginx + PHP-FPM + MySQL + Redis，版本满足安装要求 | Standard Stack 给出四个实测可拉取/可运行的镜像 tag；安装向导硬性检测清单已逐项核实（Architecture Patterns §2）；官方 Nginx 伪静态配置已从离线文档原文提取并实测 |
| DEV-02 | PHP 源码 volume 挂载，改码刷新即生效 | bind mount 方案 + OPcache 处理（`opcache.revalidate_freq=0`）已实测；www-data 写挂载卷已实测通过（Code Examples §4） |
| DEV-03 | Admin 前端 Vite dev server HMR | 官方流程核实：Node 22.12.0 + `npm run dev`（端口 5173）+ 新增 `.env.development`（被 .gitignore 忽略）指向容器化 API；CORS 已由后端中间件放开 |
| DEV-04 | Uniapp dev：H5 实时编译 + 微信开发者工具预览 | 官方流程核实：`npm run dev:h5`（端口 3000）、`npm run dev:mp-weixin` → `dist/dev/mp-weixin` → 微信开发者工具；VITE_API_URL 必须显式设置（源码级证据） |
| DEV-05 | 安装向导走通注册→下单→后台管理 | 向导完整机制（路由链 `/api/install/index?step=N` → `public/index.php` hook → `install/index.php`）已用真实 php:8.3-fpm + nginx:1.27-alpine 容器端到端实测返回 JSON；三个上游坑（库名锁定 tigshop、永远导入 pure.sql、库须预创建）已定位并给出规避 |
</phase_requirements>

## Summary

Tigshop 本地开发环境可以**完全用一套自建的 docker-compose 资产**实现：Nginx + PHP-FPM 8.3 + MySQL 8.0 + Redis 7.2 + 队列 worker 五个服务，`./php` 源码目录同时 bind mount 进 nginx/php/queue 容器，改 PHP 码刷新即生效（容器内 OPcache 设 `revalidate_freq=0`）。官方《PHP版-Docker部署(BETA)》文档引用的现成资产（`.example.docker.env`、`docker/php/Dockerfile`、`docker/php/supervisord.conf`、`docker-install.sh`）**在本仓库不存在** [VERIFIED: 仓库根目录与 php/ 文件列表]，无法直接复用，但其拓扑思路（supervisord 同时守护 `queue:work` + `swoole`）已被参考并改造为 compose 原生方式（独立 queue 服务，开源版不需要 swoole）。

安装向导（DEV-05）是本阶段风险最高的一环，研究已把它完全摸清：向导 UI 是 PC 构建产物里的客户端路由 `/install`（`pc/install/index.html` 预渲染页），其 XHR 走 `install/index?step=N` 相对路径，经 axios baseURL（构建期钉死 `/api/`）变为 `/api/install/index?step=N`，由 Nginx 的 API rewrite 送入 `index.php?s=...`，再被 `public/index.php` 第 18 行的 install hook 拦截执行 `install/index.php` [VERIFIED: 本机 nginx+php-fpm 容器实测返回向导 JSON]。向导有三个上游坑必须规避：**①数据库名只能填 `tigshop`**（向导用 `str_replace("NAME = test",...)` 替换，但本仓库 `.example.env` 是 `NAME = tigshop`，替换不生效）；**②向导永远导入 pure.sql**（`$_POST['sql']` 判空 bug，demo 选项无效）；**③数据库必须预先创建**（建库代码被注释掉）。这三点决定了 compose 里 MySQL 必须用 `MYSQL_DATABASE=tigshop` 预建库。

前端 dev server 建议**放 Mac 本机**（nvm 已装 Node 22.12.0，官方钉版），不进容器：官方文档流程就是宿主机流程；微信开发者工具直接打开宿主机 `dist/dev/mp-weixin` 目录最顺；避免 macOS bind mount 上跑 Vite/Uniapp watcher + node_modules 的性能与平台二进制（esbuild/sass）问题。两个前端仓库都缺 `.env.development`（只有 `.env.production`），官方文档明确指示"复制 .env.production 重命名为 .env.development"，且两个子项目的 `.gitignore` 都已忽略 `.env.development` [VERIFIED: view/Tigshop-Admin/.gitignore、view/Tigshop-Uniapp/.gitignore] — 新增这两个文件不触碰任何被跟踪的源代码，符合源码冻结约束。

**Primary recommendation:** 新建 `docker-compose.yml`（base，Phase 2 复用）+ `docker-compose.override.yml`（本地开发默认）+ `docker/php/Dockerfile`（php:8.3-fpm + bcmath/gd/mysqli/pdo_mysql/zip/redis 扩展）+ `docker/nginx/default.conf`（官方伪静态原文 + fastcgi 块）；`docker compose up -d --build` 起后端五服务；浏览器 `http://localhost:8080/install` 走向导（库名 tigshop、主机填 mysql/redis）；前端在 Mac 本机 `nvm use 22.12.0` 后分别 `npm run dev` / `npm run dev:h5` / `npm run dev:mp-weixin`。

## Architectural Responsibility Map

| Capability | Primary Tier | Secondary Tier | Rationale |
|------------|-------------|----------------|-----------|
| HTTP 入口 / 静态资源 / URL rewrite | Nginx 容器 | — | 官方架构：Nginx 唯一入口，PC/admin/mobile 静态产物直出，/api|/adminapi rewrite 进 PHP |
| PHP 业务执行（ThinkPHP adminapi/api） | PHP-FPM 容器 | — | app_map 多应用路由（`php/config/app.php:19-27`）；不启用 Swoole |
| 数据持久化 | MySQL 8.0 容器（named volume） | — | 官方要求 MySQL ≥ 8；utf8mb4 |
| 缓存 + 队列 + JWT 黑名单 | Redis 7.2 容器 | — | `.example.env` REDIS 段 + `config/queue.php` redis 驱动 |
| 异步任务消费（超时订单/通知） | queue 容器（复用 php 镜像） | — | 官方守护命令 `php think queue:listen`（宝塔部署文档原文） |
| Admin dev server（HMR） | **Mac 本机（Node 22.12.0）** | — | 官方文档流程；Vite HMR 走宿主机无挂载损耗 |
| Uniapp dev（H5 编译 / mp-weixin 产物） | **Mac 本机（Node 22.12.0）** | — | 微信开发者工具需打开宿主机 dist 目录；官方文档流程 |
| 微信开发者工具预览 | Mac 本机 GUI | — | 无法容器化 |
| PC 商城前台 | Nginx 容器直出 `php/public/pc/` | — | 预构建 CSR 产物，本阶段无源码、无需 Node |

## Standard Stack

### Core（Docker 镜像 — 均已于本机实际拉取验证）

| Image | Tag | Pulled Version | Purpose | Why Standard |
|-------|-----|----------------|---------|--------------|
| php | `8.3-fpm` | PHP 8.3.33 [VERIFIED: docker run 实测] | PHP-FPM + think CLI + queue worker 基座 | 安装向导硬性要求 PHP ≥ 8.2（`php/public/install/index.php:96-98`）；8.3 是 PECL 生态最成熟版本（STACK.md 既定结论） |
| nginx | `1.27-alpine` | nginx/1.27.5 [VERIFIED: docker run 实测] | HTTP 入口 + 静态 + 反代 FPM | 官方部署文档唯一推荐的 Web 服务器 |
| mysql | `8.0` | [VERIFIED: docker pull 成功] | 主数据库 | 官方技术栈文档"部署环境要求 MySQL >= 8"；5.7 已 EOL |
| redis | `7.2-alpine` | [VERIFIED: docker pull 成功] | 缓存/队列/JWT 黑名单 | STACK.md 既定基线；think-queue 默认驱动 |

### Supporting（宿主机工具链）

| Tool | Version | Purpose | When to Use |
|------|---------|---------|-------------|
| Node.js | **22.12.0**（nvm，本机已装）[VERIFIED: tigshopkf Node.js 安装文档 + `ls ~/.nvm/versions/node` 实测] | Admin/Uniapp dev server 与构建 | 两个前端的 dev/build 全程 |
| npm registry | `https://registry.npmmirror.com` | 国内依赖加速 | `npm ci` 时 |
| 微信开发者工具 | 已安装（wechatwebdevtools.app）[VERIFIED: /Applications 实测] | mp-weixin 实时预览 | DEV-04 |
| Docker Desktop | 29.5.3 / Compose v5.1.4 [VERIFIED: docker version 实测] | 容器运行时 | 全程 |

### Alternatives Considered

| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| 自建 docker-compose 资产 | 官方 Docker(BETA) 资产 | 官方资产**不在本仓库**（无 `docker/`、`docker-install.sh`、`.example.docker.env`）[VERIFIED: 文件系统] — 只能参考其文档描述自建 |
| 前端跑宿主机 | 前端也容器化 | 容器化需处理 node_modules 平台二进制冲突（esbuild darwin-arm64 vs linux-arm64）、挂载卷 watcher 性能、微信开发者工具跨容器取 dist；宿主机方案是官方文档原流程，推荐宿主机 |
| php:8.3-fpm + docker-php-ext-install | 宝塔/MAMP（官方 MacOS 文档方案） | 官方 MacOS 篇用 MAMP PRO（付费、非 Docker），与用户"全 Docker"硬约束冲突 — 仅借用其 Nginx 伪静态配置，运行时放容器 |
| queue 独立容器 | supervisord 单容器（官方 Docker 文档方式） | supervisord 把 queue+swoole 塞进 PHP 容器；compose 原生服务更清晰、日志可分离、Phase 2 可直接复用为常驻 worker 服务 |
| `queue:listen` | `queue:work` | listen 每任务 fork 子进程、改码即生效，适合开发；work 是常驻守护需重启才能感知代码变化 — 开发用 listen（官方宝塔文档即用 listen），Phase 2 生产可换 work |

**Installation（本阶段不装 npm 新包 — 均为官方镜像 + 既有 lockfile）：**
```bash
docker compose up -d --build          # 后端五服务
cd view/Tigshop-Admin  && nvm use 22.12.0 && npm ci --registry=https://registry.npmmirror.com
cd view/Tigshop-Uniapp && nvm use 22.12.0 && npm ci --registry=https://registry.npmmirror.com
```

## Package Legitimacy Audit

本阶段**不向项目引入任何新的 npm/pip 包**：PHP 依赖已由仓库内提交的 `php/vendor/` 提供（无 composer.lock，**严禁** `composer install/update`，见 Pitfall #7）；前端依赖全部来自已提交的 `package-lock.json`（`npm ci` 严格按锁文件安装）。唯一的外部制品是 Docker Hub 官方镜像：

| Package | Registry | Age | Downloads | Source Repo | Verdict | Disposition |
|---------|----------|-----|-----------|-------------|---------|-------------|
| php:8.3-fpm | Docker Hub official image | 官方维护 | 官方镜像 | github.com/docker-library/php | OK（本机 pull+run 实测 PHP 8.3.33） | Approved |
| nginx:1.27-alpine | Docker Hub official image | 官方维护 | 官方镜像 | github.com/nginx/docker-nginx | OK（本机 pull+run 实测 nginx/1.27.5） | Approved |
| mysql:8.0 | Docker Hub official image | 官方维护 | 官方镜像 | github.com/docker-library/mysql | OK（本机 pull 实测成功） | Approved |
| redis:7.2-alpine | Docker Hub official image | 官方维护 | 官方镜像 | github.com/docker-library/redis | OK（本机 pull 实测成功） | Approved |

**Packages removed due to [SLOP] verdict:** none
**Packages flagged as suspicious [SUS]:** none

*注：Docker Hub 官方镜像的合法性验证方式与 npm 包不同 — 本研究对四个镜像逐一执行了真实 `docker pull`/`docker run`（阳性验证），而非仅 registry 查询。`*

## Architecture Patterns

### System Architecture Diagram

```
Mac 宿主机
│
├─ docker compose 网络（后端全容器）
│   │
│   │   浏览器/微信开发者工具 ──► http://localhost:8080
│   │                              │
│   │                          nginx:1.27-alpine（唯一入口，挂载 ./php:ro 读静态）
│   │                              │
│   │        ┌─ location /        ─┤─► /pc/$uri → /pc/index.html（PC 预构建 CSR）
│   │        ├─ location /admin   ─┤─► /admin/index.html（后台 SPA 产物）
│   │        ├─ location /mobile  ─┤─► /mobile/index.html（H5 产物）
│   │        ├─ location /static  ─┤─► 移动端静态资源
│   │        ├─ ~ ^/(api|adminapi|im) ─► rewrite → /index.php?s=$1 ─► fastcgi ─► php:9000
│   │        └─ ~ \.php$          ─┘─► fastcgi_pass php:9000（含 /install/index.php）
│   │                              │
│   │                          php:8.3-fpm（自建镜像，挂载 ./php 读写）
│   │                          ├─ public/index.php → ThinkPHP 多应用（adminapi/api）
│   │                          ├─ install hook：$_REQUEST['s'] 含 /install → 执行 install/index.php
│   │                          └─ think（CLI，docker exec 进入执行）
│   │                              │  ▲
│   │        ┌─────────────────────┤  │
│   │        ▼                     ▼  │
│   │   mysql:8.0            redis:7.2-alpine
│   │   (MYSQL_DATABASE=     (cache+queue，无密码，
│   │    tigshop 预建库)      SELECT=1)
│   │        ▲                     ▲
│   │        └────────── queue 容器（同 php 镜像，command: php think queue:listen）
│   │
│   └─ 端口映射建议：8080→nginx:80；3307→mysql:3306（可选，供 GUI 工具）；6380→redis:6379（可选）
│
└─ 宿主机进程（Node 22.12.0 via nvm）
    ├─ view/Tigshop-Admin  npm run dev      → http://localhost:5173（Vite HMR）
    │    └─ .env.development: VITE_BASE_URL=http://localhost:8080 → 跨域直调容器 API（后端 CORS=*）
    ├─ view/Tigshop-Uniapp npm run dev:h5   → http://localhost:3000（H5 实时编译）
    │    └─ .env.development: VITE_API_URL=http://localhost:8080
    └─ view/Tigshop-Uniapp npm run dev:mp-weixin → dist/dev/mp-weixin（watch 编译）
         └─ 微信开发者工具打开该目录实时预览（勾选"不校验合法域名"）
```

### Recommended Project Structure（本阶段新增文件 — 全部为新增，不改动任何既有文件）

```
repo-root/
├── docker-compose.yml              # 新增：base 拓扑（Phase 2 复用）
├── docker-compose.override.yml     # 新增：本地开发默认（bind mount、dev ini、端口映射）
├── docker/
│   ├── php/
│   │   ├── Dockerfile              # 新增：php:8.3-fpm + 必装扩展
│   │   └── zz-dev.ini              # 新增：opcache.revalidate_freq=0、memory_limit=256M、上传尺寸
│   └── nginx/
│       └── default.conf            # 新增：官方伪静态原文 + fastcgi 块
├── php/.env                        # 由安装向导生成（或手动 cp .example.env 生成）；已被 php/.gitignore 忽略
├── php/install.lock                # 由安装向导生成
├── view/Tigshop-Admin/.env.development   # 新增（官方文档指示）；已被 .gitignore 忽略
└── view/Tigshop-Uniapp/.env.development  # 新增（官方文档指示）；已被 .gitignore 忽略
```

**可复用性（Phase 2 关键设计）**：`docker-compose.yml` 只放环境无关的 base（服务、网络、named volume、镜像 build）；`docker-compose.override.yml` 放本地开发特有项（bind mount 源码、zz-dev.ini、宿主端口、opcache 开发参数）。Compose 默认自动合并 override；Phase 2 服务器上用 `docker compose -f docker-compose.yml -f docker-compose.prod.yml up`，override 不生效。这是官方 Compose 标准的多环境模式。

### Pattern 1: Nginx 配置 — 官方伪静态原文 + fastcgi 补全

**What:** 官方 MacOS/宝塔/Docker 三篇文档给出的伪静态规则完全一致，逐字采用；官方 Docker(BETA) 篇补齐了 `location ~ \.php$` fastcgi 块（MacOS 篇没有，因为 MAMP 自带）。
**When to use:** `docker/nginx/default.conf` 的唯一内容来源。
**Source:** [CITED: docs/www.tigshop.com/course/tigshop-php/6547186011171138154.html（MacOS-本地部署）与 187521122683101832.html（Docker部署BETA）原文一致]

```nginx
server {
    listen 80;
    server_name _;
    root /var/www/html/public;          # 与 php 容器挂载路径一致
    index index.php index.html;
    client_max_body_size 25m;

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
    # 静态文件访问配置
    location /static {
        try_files $uri $uri/ /static/index.html;
    }
    # 接口访问（安装向导的 XHR /api/install/index 也经此入口）
    location ~ ^/(api|adminapi|im) {
        if (!-e $request_filename) {
            rewrite ^(.*)$ /index.php?s=$1 last; break;
        }
    }
    # txt静态文件
    location ~ .*\.txt$ {
        try_files $uri $uri/ /index.html;
    }
    # PHP-FPM（官方 Docker 篇原文；fastcgi_pass 改为 compose 服务名）
    location ~ \.php$ {
        fastcgi_pass php:9000;
        fastcgi_index index.php;
        include fastcgi_params;
        fastcgi_param SCRIPT_FILENAME $document_root$fastcgi_script_name;
        fastcgi_param PATH_INFO $fastcgi_path_info;
    }
}
```

要点：
- **不要**加 `/ws` WebSocket 块 — 官方注明仅多商户版 IM/Pro 需要，开源版无 `im` 应用（`php/app/` 只有 adminapi、api）[VERIFIED: php/app/ 目录列表]
- **不要**加宝塔自带的 js/css/图片静态转发 — 官方 FAQ 明确警告会与伪静态冲突导致安装页空白 [CITED: 部署失败常见问题/安装失败自查文档]
- nginx 与 php 容器**必须**把 `./php` 挂到**相同容器路径**（如 `/var/www/html`），否则 `SCRIPT_FILENAME` 指向 nginx 容器内路径而 FPM 找不到文件
- 已实测：`/`、`/admin/`、`/_nuxt/*.css` 均 200；`/api/*` 正确进入 PHP handler [VERIFIED: 本机 nginx:1.27-alpine + php:8.3-fpm 实测]

### Pattern 2: PHP-FPM Dockerfile — 只装向导检测所需的扩展

**What:** php:8.3-fpm 官方镜像已内置 curl/fileinfo/json/mbstring/openssl/PDO/session/xml/Zend OPcache 等 [VERIFIED: `docker run php:8.3-fpm php -m` 实测输出: `Core ctype curl date dom fileinfo filter hash iconv json libxml mbstring mysqlnd openssl pcre PDO pdo_sqlite Phar posix random readline Reflection session SimpleXML sodium SPL sqlite3 standard tokenizer xml xmlreader xmlwriter Zend OPcache zlib`]；向导还硬性检测 **GD、mysqli、bcadd、redis** 四项（缺这些会在环境检测页标红），业务依赖还需要 pdo_mysql（ThinkPHP DB 驱动）与 zip（phpspreadsheet）。
**Source:** 向导检测项 [VERIFIED: php/public/install/index.php:173-325]；composer 硬性 ext 要求 [VERIFIED: php/composer.json:46-48 `"ext-curl": "*"`、`"ext-bcmath": "*"`]

```dockerfile
# docker/php/Dockerfile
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

注意：**不要**在镜像里 `composer install`/`COPY vendor` 额外操作 — vendor 已随源码挂载进入（见 Pitfall #7）。镜像只负责运行时与扩展。

### Pattern 3: 开发态 OPcache — revalidate_freq=0

**What:** php:8.3-fpm 默认启用 OPcache 且 `validate_timestamps=On, revalidate_freq=2` [VERIFIED: `docker run php:8.3-fpm php -i` 实测] — 即 PHP 文件改动最长 2 秒才生效，会造成"改了没反应"的困惑，不满足 DEV-02"刷新即生效"。
**How:** 挂载开发 ini（不改镜像）：

```ini
; docker/php/zz-dev.ini（compose 里 mount 到 /usr/local/etc/php/conf.d/zz-dev.ini）
opcache.validate_timestamps = 1
opcache.revalidate_freq = 0
memory_limit = 256M
upload_max_filesize = 20M
post_max_size = 25M
```

`revalidate_freq=0` = 每次请求都检查时间戳，改码刷新立即生效，同时保留 OPcache 加速。Phase 2 生产换用 `validate_timestamps=0` 的生产 ini（STACK.md 已有完整生产参数）。

### Pattern 4: 前端 dev server 放宿主机 + `.env.development` 指向容器 API

**What:** 两个前端仓库只有 `.env.production`，官方开发文档明确指示"复制 .env.production 重命名为 .env.development，基础域名修改成自己的" [CITED: tigshopkf 277213672739792148（后台-配置和发布）与 327213674433314817（移动端-开发配置）]。`.env.development` 在两个子项目的 .gitignore 中均被忽略 [VERIFIED: 两个 .gitignore 均含 `.env.development` 行]。

```bash
# view/Tigshop-Admin/.env.development（新增文件）
VITE_NODE_ENV = development
VITE_BASE_URL = http://localhost:8080
VITE_REQUEST_URL_PREFIX = /adminapi
VITE_BASE_DIR = 
VITE_SOCKET_URL = 
VITE_IS_MERCHANT = 1
VITE_IS_PRO = 1
VITE_IS_OVERSEAS = 0
VITE_IS_B2B = 0
VITE_IS_VENDOR = 0
```

```bash
# view/Tigshop-Uniapp/.env.development（新增文件）
VITE_NODE_ENV = development
VITE_API_URL = http://localhost:8080
VITE_API_PREFIX = /api/
VITE_STATIC_RESOURCE = static/mini
VITE_SOCKET_URL = 
VITE_IS_MERCHANT = 0
VITE_IS_PRO = 0
VITE_IS_B2B = 0
VITE_IS_OVERSEAS = 0
VITE_PROXY = 0
```

依据：
- Admin 请求前缀 = `VITE_BASE_URL + VITE_REQUEST_URL_PREFIX` [VERIFIED: view/Tigshop-Admin/src/utils/request.ts:5,9 — `const { VITE_BASE_URL, VITE_REQUEST_URL_PREFIX } = import.meta.env;` / `prefix: VITE_BASE_URL + VITE_REQUEST_URL_PREFIX,`]
- Admin dev server：`server: { host: "0.0.0.0", open: true }`（端口未配置 → Vite 默认 5173）[VERIFIED: view/Tigshop-Admin/vite.config.ts:47-49]；vite.config 里的 proxy 段是注释掉的 — 跨域直调依赖后端 CORS，后端全局中间件硬编码 `Access-Control-Allow-Origin: *` [VERIFIED: php/app/middleware/AllowCrossDomain.php:45 — `$header['Access-Control-Allow-Origin'] = '*';`，且 `php/app/middleware.php` 全局注册]
- **`VITE_BASE_DIR` 在 dev 必须留空**：它同时驱动 vite `base`（`(VITE_BASE_DIR ?? "") + "/"`）[VERIFIED: vite.config.ts:45] 与 vue-router history base [VERIFIED: src/router/index.ts:12 — `createWebHistory(VITE_BASE_DIR ?? "")`]；若照抄生产值 `admin`，dev 下 base 变成相对值 `admin/`，`http://localhost:5173/` 不可访问。留空后与官方文档"打开 http://localhost:5173/"一致 [CITED: tigshopkf 277213672739792148]
- Uniapp H5：`baseUrl = import.meta.env.VITE_API_URL || location.origin`（H5 分支）/ 非 H5 分支（小程序）`baseUrl = import.meta.env.VITE_API_URL` — **VITE_API_URL 必须显式设置**，否则 H5 打到 3000 端口自身、小程序打到空字符串 [VERIFIED: view/Tigshop-Uniapp/src/utils/request.ts:35-41]
- Uniapp dev server：`server: { port: 3000, host: "0.0.0.0" }` [VERIFIED: view/Tigshop-Uniapp/vite.config.ts]；manifest H5 router base 为 `/mobile` [VERIFIED: src/manifest.json — `"h5": { "router": { "mode": "history", "base": "/mobile" } }`]
- 小程序构建：`npm run dev:mp-weixin` 生成 `dist/dev/mp-weixin`（uni-cli 约定；官方文档："编译完成会在 src 同级目录下生成 dist 目录，将 dist 目录下 mp-weixin 文件上传到微信开发者工具"）[CITED: tigshopkf 327213674433314817]

### Pattern 5: 安装向导完整流程（DEV-05 主路径）

**What:** 向导 UI = PC 构建产物的客户端路由 `/install`；API = `/api/install/index?step=N`（实测链路见 Summary）。向导会：step1 协议 → step2 环境检测 → step3 连库导 SQL + 写 `.env` + 写 `install.lock`。
**实测证据：** 本机 nginx:1.27-alpine + php:8.3-fpm（裸镜像、只读挂载）下：
- `GET /api/install/index?step=1` → `{"code":0,"data":{"text":"欢迎使用 Tigshop 电商软件..."}}` ✓
- `GET /api/install/index?step=2` → 环境检测 JSON（裸镜像下 GD/mysqli/bcmath/redis 如期标 False，证明检测项真实执行）✓
- `GET /install/index.php?step=1` → 同样返回 JSON（直连路径也可用）✓

**向导表单填写值（compose 拓扑下）：**

| 表单项 | 填 | 为什么 |
|--------|-----|--------|
| 数据库地址 dbhost | `mysql` | compose 服务名，容器网络内解析 |
| 数据库端口 dbport | `3306` | 容器内端口（非宿主映射的 3307） |
| 数据库名 dbname | **`tigshop`（不可改）** | 向导 `str_replace("NAME = test", ...)` 与本仓库 `.example.env` 的 `NAME = tigshop` 不匹配，填别的库名写不进 .env（见 Pitfall #2） |
| 用户名 dbuser / 密码 dbpwd | 与 compose `MYSQL_USER`/`MYSQL_PASSWORD` 一致 | 向导不建库不建号（建库代码被注释），全靠 MySQL 容器初始化 |
| Redis 地址 redishost | `redis` | compose 服务名 |
| Redis 端口/密码/select | `6379` / 留空 / `1` | 本地 dev Redis 不设密码；select=1 对齐 `.example.env` 与 `config/cache.php` 默认 |
| 管理员 account/password | 自定义 | 向导用 password_hash 替换 SQL 里的默认 hash（实测 pure.sql 中该 hash 恰好出现 1 次，替换目标存在）|

### Anti-Patterns to Avoid

- **在 PHP 镜像里跑 `composer install/update`：** 仓库无 composer.lock；官方 FAQ 明确"Too few arguments to function think\Request::filterData()"就是依赖版本漂移导致，解法是把 vendor 恢复原样或钉 `topthink/framework=8.0.3` [CITED: 安装失败自查的几种方法]。vendor 已提交，直接挂载即可。
- **前端 dev server 塞容器：** node_modules 平台二进制冲突 + bind mount watcher 性能 + 微信开发者工具取产物路径绕路，三重摩擦；官方流程本来就是宿主机。
- **沿用官方 Docker 文档的 supervisord 单容器多进程：** 那是宝塔思维；compose 下拆服务才是标准，且开源版根本不需要 swoole 进程。
- **给本地 MySQL/Redis 映射宿主 3306/6379 默认端口：** Mac 上可能有本机 MySQL/Redis 占用；映射 3307/6380 或干脆不映射（容器网络内互联即可，GUI 工具需要时再开）。
- **自行编写数据库 schema/seed：** 官方 pure.sql（1.8MB，172 张表量级）是唯一权威初始化来源，手写必然缺表缺数据。

## Don't Hand-Roll

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| PHP 扩展编译 | 手写 ./configure && make | `docker-php-ext-install` + `pecl install redis` | 官方镜像专用脚本自动处理依赖与启用 |
| 数据库初始化 | 手写 DDL / 导出演示数据 | 安装向导 或 `mysql < php/database/pure.sql` | pure.sql/demo.sql 在仓库内 [VERIFIED: php/database/ 目录]，向导含 admin 账号密码替换逻辑 |
| 队列守护 | nohup / 自写循环脚本 | `php think queue:listen`（think-queue 内置命令）[VERIFIED: php/vendor/topthink/think-queue/src/queue/command/Listen.php 存在] | 信号处理、失败重试、超时控制均已内置 |
| 前端热更新 | 自建静态服务器+轮询 | Vite dev server / uni CLI dev 模式 | HMR 协议、sourcemap、uni 多端编译都不是静态服务能替代的 |
| 进程编排 | 单个巨容器 + supervisord | docker-compose 服务拆分 | 日志/重启策略/资源隔离都是 compose 原语 |

**Key insight:** 这个阶段的所有"造轮子"诱惑都来自不熟悉官方资产 — 官方已给出 Nginx 规则、SQL 初始化、队列命令、Node 钉版；我们的新增价值只在 compose 拓扑与 Dockerfile，其余照抄官方。

## Common Pitfalls

### Pitfall 1: 安装向导 XHR 打到 SPA fallback 拿到 HTML（最隐蔽）
**What goes wrong:** 直接请求 `/install/index?step=1`（不带 .php）会被 Nginx `try_files` 兜底到 `/pc/index.html` 返回 HTML，而非向导 JSON [VERIFIED: 本机 nginx 实测返回 4505 字节 text/html]。
**Why it happens:** 向导前端 axios baseURL 构建期钉死为 `VITE_API_URL+VITE_API_PREFIX` = `""+"/api"` [VERIFIED: php/public/pc/_nuxt/BoLQ9Xhu.js — `{VITE_API_URL:Qle,VITE_API_PREFIX:Jle}={VITE_API_PREFIX:"/api",VITE_API_URL:""}`]，真实 XHR 是 `/api/install/index?step=N`，经 API rewrite → `index.php?s=/api/install/index&step=N` → `public/index.php:18` 的 hook（`strpos($_REQUEST['s'],'/install')` 位置 4，真值）→ 拦截执行 install/index.php。
**How to avoid:** Nginx 配置必须**逐字保留** `location ~ ^/(api|adminapi|im)` rewrite 块；不要"优化"掉它。手动验证向导 API 时用 `/api/install/index?step=1` 或 `/install/index.php?step=1`，不要用 `/install/index`。
**Warning signs:** 向导页面卡在加载/报 JSON 解析错误；curl 返回 HTML 而非 JSON。

### Pitfall 2: 向导安装时数据库名被锁定为 tigshop
**What goes wrong:** 向导把表单里的 dbname 用 `str_replace("NAME = test", 'NAME = '.$dbName, $config)` 写入 .env [VERIFIED: php/public/install/index.php:517]，但本仓库 `.example.env` 里是 `NAME = tigshop` [VERIFIED: od 字节 dump — `N A M E   =   t i g s h o p`]，模式不匹配 → 静默不替换 → .env 里库名永远是 tigshop。
**How to avoid:** compose 里 `MYSQL_DATABASE=tigshop`、向导表单 dbname 填 `tigshop`，保持一致即无坑。
**Warning signs:** 安装"成功"但站点报数据库不存在/连接拒绝。

### Pitfall 3: 向导的"演示数据"选项无效，永远导入 pure.sql
**What goes wrong:** 向导判断 `isset($_POST['sql']) && $_POST['sql'] == 2` 才用 demo.sql [VERIFIED: php/public/install/index.php:441-445]，但前端以 JSON body 提交（`php://input`），`$_POST` 永远为空 → 永远 pure.sql。
**How to avoid:** 想要演示商品数据，跳过向导走手动导入 demo.sql（见 Pattern 5 备选路径）；或接受纯净库。
**Warning signs:** 选了 demo 安装完后台无演示商品 — 这是上游 bug，不是部署错误。

### Pitfall 4: 数据库必须预先创建，向导不建库
**What goes wrong:** 向导连库后检查 `information_schema.SCHEMATA`，库不存在直接报"数据库xxx不存在，请先创建数据库！"（建库代码整段被注释）[VERIFIED: php/public/install/index.php:439-482]。官方文档也明确"mysql数据库需要您用宝塔或者其他数据库连接工具提前创建好" [CITED: 安装界面使用方法]。
**How to avoid:** MySQL 容器用 `MYSQL_DATABASE=tigshop` 初始化 — 首次启动自动建库（utf8mb4 由服务端默认/显式 command 保证）。

### Pitfall 5: OPcache 默认 2 秒校验窗口，"改码不生效"
**What goes wrong:** php:8.3-fpm 默认 `opcache.validate_timestamps=On, revalidate_freq=2` [VERIFIED: php -i 实测] — 改动最长 2 秒才被感知。
**How to avoid:** Pattern 3 的 `zz-dev.ini`（`revalidate_freq=0`）。不要直接 `opcache.enable=0` — 留着加速，只关校验间隔。

### Pitfall 6: Node 版本漂移 — 当前 shell 是 Node 26
**What goes wrong:** 本机默认 `node -v` = v26.8.2 [VERIFIED: 实测]；Uniapp 3.0.0-alpha 工具链只在 Node 22 上验证过（STACK.md 红线：不选 Node 24+）。官方文档钉版 22.12.0 [CITED: tigshopkf Node.js 安装]。
**How to avoid:** 每个前端终端先 `nvm use 22.12.0`（已装 [VERIFIED: ~/.nvm/versions/node/v22.12.0 存在]）。可用 `.nvmrc`？— 不行，那属于在前端子项目新增文件之外更优，但为免争议，文档化命令即可（planner 决策）。
**Warning signs:** `npm ci` 或 `uni` 编译报引擎/语法错误。

### Pitfall 7: composer install 毁掉 vendor（无 composer.lock）
**What goes wrong:** 仓库**没有 composer.lock** [VERIFIED: php/composer.lock 不存在]，`composer install` 会按 `^8.0` 等范围拉最新依赖 → 触发官方 FAQ 的框架不兼容错误（Too few arguments...）。
**How to avoid:** PHP 依赖永远用仓库内 vendor（挂载进容器即得）；镜像 Dockerfile 里不出现 composer 任何命令。
**Warning signs:** 接口 500、`think\Request::filterData()` 报错。

### Pitfall 8: macOS bind mount 权限与性能
**What goes wrong:** ①容器内 www-data (uid 33) 写 Mac 挂载目录；②vendor 306MB 小文件经文件共享层的读取性能。
**Findings:** ①已实测 www-data 可在挂载卷创建/删除文件（Docker Desktop 文件共享不强制 uid 映射）[VERIFIED: `docker run -v .../php:/var/www/html php:8.3-fpm su www-data touch .writetest` 成功] — 向导写 .env、ThinkPHP 写 runtime/ 都畅通；②Docker Desktop 29.x 默认 VirtioFS，对此规模项目足够 [ASSUMED: Docker Desktop ≥4.6 默认 VirtioFS 为训练知识，未实测基准]。
**How to avoid:** 不要给挂载加 `:ro`（研究实测 :ro 会让向导 step2 的 /public、/runtime 权限检测标红）；不要挂 node_modules 进容器。

### Pitfall 9: queue:work 在开发中跑旧代码
**What goes wrong:** `queue:work` 是常驻守护进程，加载的 PHP 代码驻留内存，改 job 代码后必须重启 worker 才生效。
**How to avoid:** 本地用 `php think queue:listen`（官方宝塔文档原文命令 [CITED: Linux/宝塔部署文档 §定时队列任务配置]）— listen 每任务 fork 子进程执行 `queue:work --once`，代码改动下一个任务即生效。Phase 2 生产再评估 work + 发布重启。
**Warning signs:** 改了 `php/app/job/` 逻辑，队列行为不变。

### Pitfall 10: 小程序 appid 是上游 demo 值
**What goes wrong:** `manifest.json` 里 mp-weixin appid 为 `wxdc90383315466eac` [VERIFIED: view/Tigshop-Uniapp/src/manifest.json mp-weixin 块] — 上游 demo appid；导入微信开发者工具会提示 appid 不匹配或无权限。
**How to avoid:** manifest.json 属源代码**不能改**。在生成的 `dist/dev/mp-weixin/project.config.json`（构建产物、被 .gitignore 忽略）里改 appid 为自有小程序 appid，或在开发者工具导入时选"测试号"。
**Warning signs:** 开发者工具报"appid 不存在/无权限"。

### Pitfall 11: .example.env 是 CR-only 行尾 — 无害但别"修复"它
**What goes wrong:** `.example.env` 全部为 `\r`（经典 Mac）行尾、无 `\n` [VERIFIED: od 字节 dump]。
**Findings:** ThinkPHP `Env::load` 用 `parse_ini_file($file, true, INI_SCANNER_RAW)` [VERIFIED: php/vendor/topthink/framework/src/think/Env.php load 方法]；已用本机 PHP 8.5.10 实测 CR-only 文件**解析完全正确**（APP/JWT/DB/REDIS/QUEUE 各 section 与键值全部正确读出）。向导写 .env 是字节级复制+str_replace，CR 行尾被原样保留 — 依然可解析。
**How to avoid:** 不要"好心"把 .example.env 转成 LF（那是改源代码）；手动建 .env 时也无需关心行尾。

### Pitfall 12: MySQL 8.0 认证插件 — 无需降级
**What goes wrong:** 老旧教程让 MySQL 8 加 `--default-authentication-plugin=mysql_native_password`。
**Findings:** php:8.3 的 mysqlnd 原生支持 caching_sha2_password，向导用 `mysqli_real_connect` 连接 MySQL 8.0 无障 [ASSUMED: mysqlnd ≥7.4 支持 caching_sha2 为 PHP 官方文档级知识；本研究未实测连接 — 执行期向导 step3 即验证]。
**How to avoid:** MySQL 容器用默认配置即可；如 step3 报连接错误再回查（有 `MYSQL_NATIVE_PASSWORD=1` 环境变量兜底路径）。

## Code Examples

### 1. docker-compose.yml（base — Phase 2 复用）

```yaml
# Source: 本研究综合官方文档拓扑 + 实测验证
services:
  nginx:
    image: nginx:1.27-alpine
    depends_on: [php]
    volumes:
      - ./php:/var/www/html
      - ./docker/nginx/default.conf:/etc/nginx/conf.d/default.conf:ro
    ports:
      - "${HTTP_PORT:-8080}:80"

  php:
    build: ./docker/php
    volumes:
      - ./php:/var/www/html
      - ./docker/php/zz-dev.ini:/usr/local/etc/php/conf.d/zz-dev.ini:ro
    depends_on: [mysql, redis]

  queue:
    build: ./docker/php
    command: php /var/www/html/think queue:listen
    volumes:
      - ./php:/var/www/html
      - ./docker/php/zz-dev.ini:/usr/local/etc/php/conf.d/zz-dev.ini:ro
    depends_on: [mysql, redis]
    restart: unless-stopped   # .env 生成前会 crash-loop，安装完成后自愈

  mysql:
    image: mysql:8.0
    environment:
      MYSQL_ROOT_PASSWORD: ${DB_ROOT_PASSWORD:-root123456}
      MYSQL_DATABASE: tigshop          # 不可改 — 见 Pitfall #2
      MYSQL_USER: tigshop
      MYSQL_PASSWORD: ${DB_PASSWORD:-tigshop123456}
      TZ: Asia/Shanghai
    command: --character-set-server=utf8mb4 --collation-server=utf8mb4_0900_ai_ci
    volumes:
      - mysql-data:/var/lib/mysql
    ports:
      - "127.0.0.1:${MYSQL_PORT:-3307}:3306"   # 仅供宿主机 GUI 工具；可删

  redis:
    image: redis:7.2-alpine
    volumes:
      - redis-data:/data
    ports:
      - "127.0.0.1:${REDIS_PORT:-6380}:6379"   # 可选

volumes:
  mysql-data:
  redis-data:
```

（拆分时把 ports/bind-mount/zz-dev.ini 移到 `docker-compose.override.yml`，base 保持环境无关 — 见 Architecture Patterns §可复用性。）

### 2. 验证清单命令（执行后自检）

```bash
# 向导 API 路由链（注意必须用 /api/ 前缀路径或 .php 直连 — Pitfall #1）
curl -s 'http://localhost:8080/api/install/index?step=2' | python3 -m json.tool
# 期望：GD/mysqli/BC-math/redis 全部 "status": true；/public、/runtime 目录权限 true

# PHP 改码即时生效
docker compose exec php sh -c 'php -r "echo ini_get(\"opcache.revalidate_freq\");"'   # 期望 0

# 队列 worker 在线
docker compose logs queue | tail -5

# 数据库
docker compose exec mysql mysql -utigshop -ptigshop123456 tigshop -e "SHOW TABLES;" | head
```

### 3. 手动初始化备选路径（向导之外的确定性路线，也用于"重置环境"）

```bash
# 手动路线 = 官方《手动修改env配置和导入数据库》文档的 Docker 化
cp php/.example.env php/.env
# 编辑 php/.env：DB HOST=mysql、USER=tigshop、PASS=<与compose一致>、REDIS HOST=redis
docker compose exec -T mysql mysql -uroot -proot123456 tigshop < php/database/pure.sql   # 或 demo.sql
echo "manual install" > php/install.lock   # 阻止向导重复安装（与 .env 存在等效）

# 重置环境（重装）：
rm -f php/.env php/install.lock
docker compose exec mysql mysql -uroot -proot123456 -e "DROP DATABASE tigshop; CREATE DATABASE tigshop CHARACTER SET utf8mb4;"
# 然后重走向导 http://localhost:8080/install
```

依据：向导守卫 `if (file_exists(APP_DIR . 'install.lock') || file_exists(APP_DIR . '/.env'))` 即拒装 [VERIFIED: php/public/install/index.php:31-39]；install.lock 与 .env 都在 `php/` 根目录（APP_DIR），不在 public/ 下（向导提示文案说 public 是误导，代码为准）。

### 4. 挂载可写性实测记录（供 planner 引用）

```
$ docker run --rm -v $PWD/php:/var/www/html php:8.3-fpm sh -c \
    'su -s /bin/sh www-data -c "touch /var/www/html/.writetest && echo WRITABLE && rm ..."'
uid=33(www-data) gid=33(www-data)
WRITABLE
# 宿主机无残留 ✓
```

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| MAMP PRO 本地环境（官方 MacOS 篇） | Docker Compose 全容器 | 用户硬约束（全 Docker） | 环境可复制、与 Phase 2 服务器拓扑同构 |
| 宝塔面板部署（官方 Linux 篇） | compose 服务编排 | 项目选型 | 无面板攻击面；配置即代码 |
| supervisord 单容器多进程（官方 Docker BETA 篇） | compose 服务拆分（queue 独立） | 本研究改造 | 日志分离、重启策略独立、无 swoole 冗余进程 |
| 前端容器化 dev | 宿主机 nvm 钉版 Node 22.12.0 | 本研究建议 | 避开挂载 watcher/node_modules 平台冲突；微信开发者工具直通 |

**Deprecated/outdated（本仓库语境下）：**
- 官方 Docker(BETA) 文档引用的资产文件：在本仓库不存在，参考价值限于拓扑思路
- MySQL 5.7：EOL，官方技术栈文档虽写"MySQL 5.7+"但其部署环境要求"MySQL >= 8"，以 8.0 为准
- Swoole：开源版非必需（向导检测中 swoole 仅展示不拦截），本阶段不装

## Assumptions Log

| # | Claim | Section | Risk if Wrong |
|---|-------|---------|---------------|
| A1 | Docker Desktop ≥4.6 默认 VirtioFS，bind mount 性能对本项目足够 | Pitfall #8 | 低 — 若慢可开 `:cached` 一致性或排除 runtime/；不阻塞方案成立 |
| A2 | php:8.3 mysqlnd 直连 MySQL 8.0 caching_sha2_password 无障碍 | Pitfall #12 | 低 — 向导 step3 即暴露；兜底 `command: --mysql-native-password=ON` |
| A3 | `uni` H5 dev server 在 manifest `router.base=/mobile` 下的实际访问 URL 形态（可能是 http://localhost:3000/mobile/） | Pattern 4 | 低 — `npm run dev:h5` 启动时 CLI 会打印确切 Local URL，照抄即可 |
| A4 | MySQL 8.0 镜像默认字符集 utf8mb4 | Code Examples §1 | 极低 — compose 已显式 `--character-set-server=utf8mb4` 覆盖；且 pure.sql 建表语句显式 `CHARSET=utf8mb3` 不依赖库默认 [VERIFIED: pure.sql CREATE TABLE 行] |
| A5 | 微信开发者工具导入项目时可改 appid/用测试号绕过 manifest 中的上游 appid | Pitfall #10 | 低 — 最坏情况改 dist 产物 project.config.json（非源码） |

**若本表清空条件以外的确认需求：** A2 会在执行期向导 step3 自动得到验证（连接失败会立即报错），无需用户提前确认。

## Open Questions (RESOLVED)

1. **Admin dev 下 `VITE_IS_MERCHANT=1 / VITE_IS_PRO=1` 是否该照抄生产值？**
   - What we know: `.env.production` 里两者为 1；开源版无对应后端路由，菜单可能显示但点了无效
   - What's unclear: 官方文档未说明开源版开发态应填什么
   - Recommendation: 照抄（与官方"复制重命名"流程一致）；若后台出现无效菜单，改 0 重试 — 执行期观察项
   - **RESOLVED:** 照抄生产值 — 01-02-PLAN Task 1 已采纳：VITE_IS_MERCHANT=1 / VITE_IS_PRO=1 逐字复制自 .env.production；若后台出现无效菜单属上游旗标语义，不影响 DEV-03 验收，执行期观察即可。

2. **queue 容器在 .env 生成前的 crash-loop 是否可接受？**
   - What we know: 无 .env 时 ThinkPHP 用默认 127.0.0.1 redis 连接失败 → 进程退出 → restart 策略拉起
   - What's unclear: 失败退出的具体时机（连不上 redis 是否立即 fatal）
   - Recommendation: 可接受（日志安静后自然恢复）；或 planner 给 queue 加 profile，安装完成后 `docker compose --profile worker up -d` 启用
   - **RESOLVED:** 接受 crash-loop，不加 profile — 01-01-PLAN Task 1 已采纳：queue 容器 restart: unless-stopped，.env 生成前 crash-loop 属预期、安装后自愈；01-01 Task 2 以 queue 进入 running 为验收项。

3. **H5 dev 与生产 `/mobile` base 的一致性**
   - What we know: manifest h5 router base = `/mobile`；生产 H5 产物由 nginx `/mobile` location 服务
   - What's unclear: dev server 下页面内跳转/资源是否完全等价
   - Recommendation: DEV-04 验收以"页面可打开、接口走通"为准；base 差异属 uni 官方行为，不需对齐
   - **RESOLVED:** 无需对齐 — 01-02-PLAN Task 2 已采纳：H5 dev 实际访问 URL 以 `npm run dev:h5` CLI 打印为准（可能为 http://localhost:3000/mobile/）；页面可打开、接口走通即达成 DEV-04。

## Environment Availability

| Dependency | Required By | Available | Version | Fallback |
|------------|------------|-----------|---------|----------|
| Docker Desktop + Compose v2 | 全部容器 | ✓ | Docker 29.5.3 / Compose v5.1.4（linux/aarch64，16GB 内存分配） | — |
| Node.js 22.12.0（nvm） | DEV-03 / DEV-04 | ✓ | v22.12.0 已装（当前 shell 默认 v26.8.2，须 `nvm use`） | `nvm install 22.12.0` |
| npm（随 Node） | 前端依赖安装 | ✓ | 随 22.12.0（10.x） | — |
| 微信开发者工具 | DEV-04 小程序预览 | ✓ | /Applications/wechatwebdevtools.app | — |
| Docker Hub 拉取 | 四个镜像 | ✓ | php/nginx/mysql/redis 均实测拉取成功 | 官方文档给出国内镜像加速列表（docker.m.daocloud.io 等）[CITED: Docker部署BETA 篇] |
| 宿主机 PHP | 无 | — | （宿主机有 8.5.10 但不需要，PHP 全在容器） | — |

**Missing dependencies with no fallback:** 无
**Missing dependencies with fallback:** 无

## Security Domain

> 本阶段为本地开发环境，ASVS Level 1 适用；config 中 `security_enforcement: true`、`security_asvs_level: 1`。

### Applicable ASVS Categories

| ASVS Category | Applies | Standard Control |
|---------------|---------|-----------------|
| V2 Authentication | 间接 | 向导设置管理员密码（password_hash）；默认账号 admin 但密码由安装者设定（向导替换 SQL 中默认 hash，实测替换目标存在） |
| V3 Session Management | no | JWT 由上游实现，本阶段不触碰 |
| V4 Access Control | no | 上游 RBAC，不触碰 |
| V5 Input Validation | no（本阶段不写业务代码） | 上游 ThinkPHP validate |
| V6 Cryptography | 间接 | `.env` 的 JWT SECRET 沿用 `.example.env` 硬编码值 `342b229ae8aae1f6559b98eec9d75319`（向导不改写它）— **本地开发可接受；Phase 2 必须随机化**（已列入 Phase 2 范围） |
| V14 Configuration | yes | `.env` 与 `install.lock` 均已被 `php/.gitignore` 忽略（secrets 不入库）[VERIFIED: php/.gitignore 含 `.env`]；MySQL/Redis 宿主端口绑定 127.0.0.1（防局域网暴露）；本地 dev 保留 install 目录（重装需要），删除+屏蔽属 Phase 2 DEPLOY-06 |

### Known Threat Patterns for Docker 本地开发栈

| Pattern | STRIDE | Standard Mitigation |
|---------|--------|---------------------|
| MySQL/Redis 端口绑 0.0.0.0 被局域网访问 | Information Disclosure | compose 端口映射显式 `127.0.0.1:3307:3306` 形式（见 Code Examples §1） |
| `.env` 误提交泄露凭据 | Information Disclosure | php/.gitignore 已含 `.env`（既有）；向导生成的 .env 权限由卷挂载继承，无需 chmod |
| 安装向导暴露被重放 | Tampering | 本地环境威胁低；安装完成后 install.lock + .env 双存在即自锁（向导守卫） |
| Docker Hub 投毒镜像 | Tampering | 仅用 official images（php/nginx/mysql/redis），全部实测拉取 |
| 宿主机 Node 26 误用导致构建异常（供应链侧） | — | nvm 钉版 22.12.0 + `npm ci` 严格锁文件 |

## Sources

### Primary (HIGH confidence)
- `php/public/install/index.php` 全文精读 — 向导守卫/检测项/建库逻辑/.env 写入逻辑（行号见各引用点）
- `php/.example.env` 字节级 dump（CR-only 行尾、各键值）
- `php/vendor/topthink/framework/src/think/Env.php` — parse_ini_file 解析方式
- `php/config/app.php:14-27` — default_app/app_map 原文
- `php/config/queue.php`、`php/config/cache.php` — redis 连接与默认库
- `php/app/middleware/AllowCrossDomain.php:45`、`php/app/middleware.php` — CORS
- `php/public/pc/_nuxt/BoLQ9Xhu.js`、`BMcBJvph.js` — 安装向导前端路由与 XHR 端点（minified 逆向）
- `view/Tigshop-Admin/{package.json,vite.config.ts,.env.production,.gitignore,src/utils/request.ts,src/router/index.ts}` — Admin dev 全部事实
- `view/Tigshop-Uniapp/{package.json,vite.config.ts,.env.production,.gitignore,src/manifest.json,src/utils/request.ts}` — Uniapp dev 全部事实
- 离线官方文档（逐篇精读正文）：tigshop-php/6547186011171138154（MacOS-本地部署）、187521122683101832（Docker部署BETA）、4317185948592632527（部署教程）、227260428699149653（技术栈-PHP版）、377314004096774189（安装界面使用方法）、787314018068954332（手动修改env配置和导入数据库）、7967185949630559264（Linux/宝塔部署）、37733381321433342（部署失败常见问题）、627442744978079106（安装失败自查）、547355552703446650（后台图片上传失败）、187491767933485125（小程序部署常见问题）；tigshopkf/757261224672535953（Node.js 安装）、167261263592747767（vue3+vite 安装配置）、277213672739792148（后台-配置和发布）、327213674433314817（移动端-开发配置）
- **本机实测**：nginx:1.27-alpine + php:8.3-fpm 容器跑真实仓库源码，验证 `/api/install/index?step=1|2` 返回向导 JSON、静态路径全 200、`/install/index`（无 .php）返回 SPA HTML 的反证；`php:8.3-fpm` 扩展清单与 OPcache 默认值；www-data 写挂载卷；PHP 8.5.10 解析 CR-only env；mysql:8.0/redis:7.2-alpine 拉取
- `.planning/research/STACK.md`、`.planning/research/SUMMARY.md` — 既有研究（PHP 8.3/MySQL 8.0/Redis 7.2/Node 22.12.0 基线）

### Secondary (MEDIUM confidence)
- 官方演示站行为探测：`https://demo.tigshop.cn/install/index.php?step=2` 返回向导 JSON（带 CORS 头）、`/install/index?step=2` 返回 HTML — 佐证向导路由行为与官方线上配置一致
- `.planning/codebase/`（ARCHITECTURE/CONVENTIONS 经 .claude/CLAUDE.md 聚合读取）

### Tertiary (LOW confidence)
- 无（本阶段未依赖任何未交叉验证的第三方信息）

## Metadata

**Confidence breakdown:**
- Standard stack: HIGH — 四个镜像全部本机 pull/run 实测；Node 钉版有官方文档+本机 nvm 双重证据
- Architecture: HIGH — Nginx 配置取自官方原文并实测；安装向导路由链端到端实测；前端 dev 流程有官方文档+源码双重证据
- Pitfalls: HIGH — 12 个坑中 10 个有代码级/实测证据，2 个（A1 VirtioFS、A2 caching_sha2）显式降级为 ASSUMED

**Research date:** 2026-09-19
**Valid until:** 2026-10-19（Docker 镜像 tag 与 Node LTS 节奏稳定；上游仓库如同步新版需复核 install/index.php 与 .example.env）

## Project Constraints (from CLAUDE.md)

`.claude/CLAUDE.md` 存在（GSD 生成）。与本阶段相关的可执行指令：
- **Tech stack**: PHP 版（ThinkPHP 8），不考虑 Java 版 — 本研究遵循
- **Licensing**: Apache-2.0，"Powered by Tigshop" 版权标识原则上需保留 — 本阶段无 UI 改动
- **GSD Workflow Enforcement**: 文件修改须走 GSD 命令流程 — 本阶段执行期遵守（当前处于 /gsd-plan-phase 研究子流程内）
- CLAUDE.md 中 STACK/CONVENTIONS/ARCHITECTURE 段为 `.planning/codebase/` 的聚合镜像，与本研究结论一致（无冲突指令）
