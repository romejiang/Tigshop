# Walking Skeleton — FastShop（基于 Tigshop PHP 版）

**Phase:** 1 — 本地 Mac Docker 开发环境
**Generated:** 2026-09-19

## Capability Proven End-to-End

> 开发者在 Mac 上执行 `docker compose up -d --build`，随后通过 `http://localhost:8080/install` 的安装向导完成一次真实的数据库写入（pure.sql 导入 + `.env` + `install.lock` 生成），即可访问 PC 商城、后台 SPA 与 H5；Admin dev server（5173）与 Uniapp dev server（3000）在宿主机直调容器化 API，改码实时生效。

## Architectural Decisions

| Decision | Choice | Rationale |
|---|---|---|
| 后端运行时 | 全 Docker Compose 五服务：nginx:1.27-alpine + 自建 php:8.3-fpm 镜像 + mysql:8.0 + redis:7.2-alpine + queue（复用 php 镜像跑 `php think queue:listen`） | 用户硬约束「Docker 全覆盖」；安装向导硬性要求 PHP ≥ 8.2；queue 拆为独立服务（compose 原语，日志/重启隔离，Phase 2 直接复用为常驻 worker） |
| 源码交付 | `./php` bind mount 至 nginx/php/queue 三容器的同一路径 `/var/www/html`（读写） | DEV-02 改码刷新生效；`SCRIPT_FILENAME` 一致性要求两容器同路径；vendor/ 已随仓库提交，容器内严禁 composer install |
| PHP 镜像扩展 | `docker-php-ext-install bcmath gd mysqli pdo_mysql zip` + `pecl install redis` | 向导硬性检测 GD/mysqli/bcadd/redis；业务依赖 pdo_mysql/zip；镜像内置 curl/mbstring/openssl/PDO/OPcache 等无需重复安装 |
| 开发态 OPcache | 挂载 `docker/php/zz-dev.ini`：`opcache.revalidate_freq=0`、`validate_timestamps=1`、`memory_limit=256M` | 官方默认 revalidate_freq=2 会导致「改码不生效」；只关校验间隔、保留 OPcache 加速；生产参数属 Phase 2 |
| Nginx 配置 | 官方伪静态原文（PC/admin/mobile/static try_files + `^/(api\|adminapi\|im)` rewrite → `index.php?s=$1` + `\.php$` fastcgi 块） | 安装向导 XHR `/api/install/index` 依赖该 rewrite 链；不加 /ws 块（开源版无 IM）、不加宝塔式静态转发（官方 FAQ 警告会致安装页空白） |
| Compose 分层 | `docker-compose.yml` = 环境无关 base（服务/网络/named volume/build/healthcheck）；`docker-compose.override.yml` = 本地开发项（bind mount、zz-dev.ini、宿主端口 8080/127.0.0.1:3307/127.0.0.1:6380） | Compose 标准多环境模式：本地 `docker compose up` 自动合并 override；Phase 2 用 `-f base -f prod` 显式排除 override |
| 数据库初始化 | MySQL 容器 `MYSQL_DATABASE=tigshop` 预建库 + 安装向导导入 pure.sql | 向导建库代码被上游注释（不预建必失败）；库名锁定 tigshop（向导 str_replace 模式与本仓库 .example.env 不匹配，填别的写不进 .env）；演示数据选项是上游 bug（永远 pure.sql） |
| 前端 dev server | Mac 宿主机 Node 22.12.0（nvm 钉版）跑 Vite/uni CLI，不进容器 | 官方文档原流程；避开 macOS bind mount watcher 性能与 esbuild/sass 平台二进制冲突；微信开发者工具需直读宿主机 dist 目录 |
| 前端 API 指向 | 新增 `view/Tigshop-Admin/.env.development`（VITE_BASE_URL=http://localhost:8080，VITE_BASE_DIR 留空）与 `view/Tigshop-Uniapp/.env.development`（VITE_API_URL=http://localhost:8080）；两文件均被各自 .gitignore 忽略 | 官方文档指示的复制重命名流程；跨域由后端中间件硬编码 `Access-Control-Allow-Origin: *` 放行；两文件非跟踪文件，符合源码冻结 |
| 数据重置路径 | `rm -f php/.env php/install.lock` + MySQL 重建 tigshop 库 → 重走向导 | 向导守卫以 .env/install.lock 双存在为已安装判据；mysql-data 为 named volume，可随时整体销毁重建 |

## Stack Touched in Phase 1

- [x] Project scaffold — `docker-compose.yml` + `docker-compose.override.yml` + `docker/php/{Dockerfile,zz-dev.ini}` + `docker/nginx/default.conf`（全部为新增文件，不触碰任何 git 跟踪的 Tigshop 源文件）
- [x] Routing — Nginx 入口路由：静态产物直出 + API rewrite → ThinkPHP 多应用（adminapi/api）+ install hook（`public/index.php:16`）
- [x] Database — 一次真实写：向导导入 pure.sql（约 172 张表）并写入 admin 账号；读：`/api/common/config/base` 等公开接口经 ThinkORM 读库
- [x] UI wired to API — 安装向导页（`pc/install/index.html` → XHR `/api/install/index?step=N`）；Admin SPA（5173 → `http://localhost:8080/adminapi`）；Uniapp H5（3000 → `http://localhost:8080/api`）
- [x] Deployment — 本地全栈一条命令运行：`docker compose up -d --build`（文档化的完整本地运行方式；云服务器部署属 Phase 2）

## Out of Scope (Deferred to Later Slices)

- 服务器部署全部内容：域名/HTTPS、install 目录屏蔽、`APP_DEBUG=false`、JWT SECRET 随机化、queue 生产化（queue:work + 重启策略）— Phase 2（DEPLOY-01..06）
- 微信支付对接、小程序提审发布、OSS/CDN、备份监控、上游同步工作流、营销启用 — v2（PAY-01/MP-01/OPS-01/OPS-02/UPSTREAM-01/MKT-01）
- 任何 Tigshop 源代码修改（含安全加固）— 永久约束，非 deferral
- Swoole、多商户/Pro 功能、短信真实通道、demo 演示数据（向导该选项为上游 bug，如需演示数据走手动 `demo.sql` 导入）
- 前端容器化 — 已决策为宿主机方案，后续阶段不得重议

## Subsequent Slice Plan

- Phase 2（服务器 Docker 化部署）：在本骨架的 base compose 上叠加 `docker-compose.prod.yml`（生产 ini、域名 + HTTPS、install 屏蔽、queue:work 常驻），复用同一 php 镜像构建定义与目录契约 `/var/www/html`；DEPLOY-01..06。

## Known Upstream Quirks Recorded（后续阶段勿再踩坑）

1. 向导写 .env 时 `str_replace("HOST = 127.0.0.1", dbhost)` 会同时替换 DB 与 REDIS 两段 → 向导完成后必须把 `php/.env` 的 `[REDIS]` 段 `HOST` 修正为 `redis`（Plan 01-01 Task 2 已内置该修正）。
2. 向导库名锁定 `tigshop`、数据库必须预建、演示数据选项无效（永远 pure.sql）。
3. `.example.env` 为 CR-only 行尾 — 可正常解析，禁止「好心」转 LF（属源码修改）。
4. 小程序 `manifest.json` 的 appid 是上游 demo 值且属源码冻结 → 微信开发者工具导入时选「测试号」或改 gitignored 产物 `dist/dev/mp-weixin/project.config.json`。
