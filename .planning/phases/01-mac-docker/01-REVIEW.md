---
phase: 01-mac-docker
reviewed: 2026-09-19T00:00:00Z
depth: standard
files_reviewed: 5
files_reviewed_list:
  - docker-compose.yml
  - docker-compose.override.yml
  - docker/php/Dockerfile
  - docker/php/zz-dev.ini
  - docker/nginx/default.conf
findings:
  critical: 2
  warning: 3
  info: 5
  total: 10
status: issues_found
adjudicated: 2026-09-19
adjudication_summary: "CR-01/CR-02/WR-01 经运行中容器实测证伪（误报）；WR-02/WR-03 成立但极小，移交 Phase 2"
---

# Phase 1: Code Review Report

**Reviewed:** 2026-09-19
**Depth:** standard
**Files Reviewed:** 5
**Status:** issues_found

## Summary

审查了 Phase 1 的本地 Docker 开发环境资产（compose 编排、PHP 镜像、dev ini、nginx 站点配置）。两处 **Critical** 均位于 `docker/php/Dockerfile`：基础镜像 `php:8.3-fpm` 默认不编译 `mbstring` 和 `curl`，而 `topthink/framework`（composer 依赖声明 `ext-mbstring`）与 `w7corp/easywechat`（声明 `ext-curl`，微信支付 SDK，正是本项目核心交易闭环所依赖）都会因此在容器内运行时致命错误。证据来自 `php/vendor/composer/installed.json` 中各包的 `require.ext-*` 声明。Dockerfile 第 7 行安装了 `libonig-dev`——它在官方 PHP 镜像中唯一的用途就是编译 mbstring——却未将其加入 `docker-php-ext-install` 列表，强烈表明是遗漏而非有意省略。此外 `zz-dev.ini` 中的 OPcache 配置因 opcache 扩展从未安装而整体失效（静默无效果）。compose 与 nginx 其余配置在本地开发约束下基本合理；仅生产暴露才成立的项已按约定降为 Info 并标注 Phase 2（DEPLOY-06）负责。

## Critical Issues

> **⚖ 编排方裁决（2026-09-19，容器实测取证）：CR-01 与 CR-02 均为误报。** 评审基于"官方镜像默认扩展清单"的推断有误——`php:8.3-fpm` 官方镜像实际**内置编译** mbstring 与 curl。运行中容器实测：`php -m` 输出含 `mbstring`、`curl`；`extension_loaded()` 双项为 true；且安装向导 17 项环境检测全绿、167 张表导入、admin 登录全链路已在执行期实证通过（若缺这两个扩展，框架首个请求即 fatal，不可能走通）。WR-01 同证伪：`conf.d/docker-php-ext-opcache.ini` 随官方镜像默认启用，`opcache.revalidate_freq` 实测为 `"0"`，`opcache_get_status` 存在。教训：对容器环境的静态推断必须以运行态 `php -m` 为准。

### CR-01: Dockerfile 未安装 mbstring，框架启动即致命错误 — 【误报，已证伪】

**File:** `docker/php/Dockerfile:6-10`
**Issue:** `php:8.3-fpm` 官方镜像默认编译的扩展不含 `mbstring`（需显式 `docker-php-ext-install mbstring`）。而 `php/vendor/composer/installed.json` 中 `topthink/framework` 声明 `"ext-mbstring": "*"`，`lcobucci/jwt`（JWT 鉴权）、`chillerlan/php-qrcode`、`maennchen/zipstream-php`、`phpoffice/phpspreadsheet` 同样硬依赖。`php/vendor/composer/platform_check.php` 只检查 PHP 版本不检查扩展，因此没有任何前置拦截——首个调用 `mb_*()` 的请求直接 `Call to undefined function` fatal，安装向导/任何 API 均无法运行。第 7 行安装的 `libonig-dev` 在该镜像中仅用于编译 mbstring，属于装好了编译依赖却漏了编译动作的明显遗漏。
**Fix:**
```dockerfile
RUN apt-get update && apt-get install -y --no-install-recommends \
        libpng-dev libjpeg62-turbo-dev libfreetype6-dev \
        libzip-dev libonig-dev \
    && docker-php-ext-configure gd --with-freetype --with-jpeg \
    && docker-php-ext-install -j$(nproc) bcmath gd mbstring mysqli pdo_mysql zip \
    ...
```

### CR-02: Dockerfile 未安装 curl，微信支付/支付宝/云存储 SDK 全部不可用 — 【误报，已证伪】

**File:** `docker/php/Dockerfile:6-13`
**Issue:** `php:8.3-fpm` 默认扩展同样不含 `curl`。`installed.json` 中声明 `ext-curl` 的包包括：`w7corp/easywechat`（微信支付，本项目 Core Value 的支付闭环）、`alipaysdk/easysdk`、`alipaysdk/openapi`、`alibabacloud/*`（短信）、`qcloud/cos-sdk-v5`（COS 存储）、`apimatic/unirest-php`（PayPal SDK 依赖）。这些 SDK 内部直接调用 `curl_*()` 函数，缺失即在支付/短信/上传路径 fatal。项目核心约束"完成真实交易闭环：下单 → 微信支付"在容器内无法达成。
**Fix:**
```dockerfile
RUN apt-get update && apt-get install -y --no-install-recommends \
        libpng-dev libjpeg62-turbo-dev libfreetype6-dev \
        libzip-dev libonig-dev libcurl4-openssl-dev \
    && docker-php-ext-configure gd --with-freetype --with-jpeg \
    && docker-php-ext-install -j$(nproc) bcmath curl gd mbstring mysqli pdo_mysql zip \
    ...
```
（`ext-fileinfo`、`ext-iconv`、`ext-sodium` 等其余依赖在官方镜像中已默认编译，无需处理；建议修复后进入容器执行 `php -m | grep -E 'mbstring|curl'` 验证。）

## Warnings

### WR-01: zz-dev.ini 的 OPcache 配置静默失效——opcache 扩展从未安装 — 【误报，已证伪】

> **⚖ 裁决：** 官方镜像默认经 `conf.d/docker-php-ext-opcache.ini` 启用 OPcache（实测该文件存在、`Zend OPcache` 已加载、`revalidate_freq` 生效为 `"0"`）。OPcache 加速真实存在，DEV-02 声明成立。

**File:** `docker/php/Dockerfile:10` + `docker/php/zz-dev.ini:4-5`
**Issue:** `zz-dev.ini` 设置 `opcache.validate_timestamps=1` / `opcache.revalidate_freq=0`，注释声明这是 DEV-02"改码刷新立即生效且保留 OPcache 加速"的设计。但 OPcache 虽随 PHP 源码捆绑，官方镜像默认**不启用**，需要 `docker-php-ext-install opcache`。未加载扩展时其 ini 指令被 PHP 静默忽略——不报错、无日志，实际运行环境完全没有 OPcache。正确性不受影响（无 OPcache 时改码本来就即时生效），但 DEV-02 声明的性能目标静默落空，且任何人看到 ini 文件都会误以为 OPcache 在工作。
**Fix:** Dockerfile 的 `docker-php-ext-install` 列表中加入 `opcache`（纯捆绑扩展，无需额外 apt 依赖）。

### WR-02: `pecl install redis` 未锁定版本，构建不可复现 — 【成立，移交 Phase 2】

**File:** `docker/php/Dockerfile:11`
**Issue:** 每次构建拉取 PECL 上 redis 扩展的最新版。未来发布的新 major 版本可能要求更高 PHP 版本或改变默认行为（如序列化器、连接默认值），导致同一 Dockerfile 在不同时点构建出行为不同的镜像，或直接构建失败。其余扩展均来自 PHP 源码捆绑（版本随 8.3 锁定），唯独 redis 是外部浮动依赖。
**Fix:**
```dockerfile
&& pecl install redis-6.1.0 \
```
（或当前验证过的兼容版本，并在注释中注明升级策略。）

### WR-03: nginx API 路由正则未锚定结尾，`/img` 等前缀被误吞 — 【成立，移交 Phase 2】

**File:** `docker/nginx/default.conf:29`
**Issue:** `location ~ ^/(api|adminapi|im)` 只锚定开头不锚定结尾，任何以 `/api`、`/adminapi`、`/im` 开头的 URI 都会进入该 location。`php/public/` 下实际存在 `img/` 目录——请求 `/img/missing.png` 时正则命中，文件不存在即被 rewrite 到 `/index.php?s=/img/missing.png`，静态 404 变成一次完整的 ThinkPHP 启动；同理 `/apple-touch-icon.png`（以 `/ap` 开头不匹配，但 `/api-docs` 之类必然命中）。语义上把"路径前缀"与"路径段"混淆了。
**Fix:**
```nginx
location ~ ^/(api|adminapi|im)(/|$) {
```
（此写法继承自官方伪静态原文，属上游缺陷的照抄；本地影响小，但修复成本极低。）

## Info

### IN-01: 基础 compose 内硬编码弱默认数据库口令

**File:** `docker-compose.yml:31,34`
**Issue:** `MYSQL_ROOT_PASSWORD` 默认 `root123456`、`MYSQL_PASSWORD` 默认 `tigshop123456`。本地风险已被 override 的 `127.0.0.1` 绑定缓解；但该文件自述"Phase 2 生产部署复用"，env 缺省回退意味着生产忘配环境变量时静默以弱口令启动。
**Fix:** Phase 2（DEPLOY-06）负责：生产 compose 去掉 `:-default` 回退（`${DB_ROOT_PASSWORD:?required}`），或将默认值移入 override。

### IN-02: `location ~ \.php$` 允许执行整个 docroot 下任意 PHP 文件

**File:** `docker/nginx/default.conf:39-45`
**Issue:** `php/config/filesystem.php` 的 public 磁盘根目录是 `public/storage`（web 根内）。若上传校验被绕过或后续功能把可写目录置于 public 下，上传的 `.php` 文件会被直接执行（经典 upload-RCE 链的最后一环）。仅生产暴露才成立。
**Fix:** Phase 2（DEPLOY-06）负责：生产配置改为仅放行 `index.php`（`location = /index.php` + rewrite 收口），或对 `/storage/` 显式禁用 PHP 执行。

### IN-03: Redis 无认证

**File:** `docker-compose.yml:46-49`
**Issue:** 容器网络内任何服务可无密码访问 Redis；本地端口已绑 `127.0.0.1`，风险限于本机其他容器。生产复用此 base 时需加 `requirepass`。
**Fix:** Phase 2（DEPLOY-06）负责。

### IN-04: 基础镜像 `php:8.3-fpm` 未做 digest 锁定

**File:** `docker/php/Dockerfile:4`
**Issue:** minor tag 会随上游 8.3.x 补丁漂移，两次构建可能得到不同 PHP 小版本。`nginx:1.27-alpine`、`mysql:8.0`、`redis:7.2-alpine` 同理。对本地开发影响很小。
**Fix:** 如需可复现构建，固定为 `php:8.3.x-fpm` 或附带 digest。

### IN-05: `rewrite ... last; break;` 中 `break` 为死代码

**File:** `docker/nginx/default.conf:31`
**Issue:** `rewrite` 带 `last` 标志后 nginx 立即发起新一轮 location 匹配，同一 server/location 块内后续的 `break;` 指令永远不会执行。无行为影响，但会让读者误以为两者有组合语义。
**Fix:** 删除行尾多余的 `break;`（或改为 `rewrite ^(.*)$ /index.php?s=$1 last;`）。

---

_Reviewed: 2026-09-19_
_Reviewer: Claude (gsd-code-reviewer)_
_Depth: standard_
