# Phase 2: 服务器 Docker 化部署 - Context

**Gathered:** 2026-09-19
**Status:** Ready for planning

<domain>
## Phase Boundary

把 Tigshop 部署为**前后端分离**形态并上线可达：

- **服务器（Docker）**：仅后端——Nginx → PHP-FPM + MySQL 8.0 + Redis 7 + 队列 worker，只服务 `/api` 与 `/adminapi`
- **阿里云 OSS + CDN**：全部前端静态站——Admin 后台、H5 移动端（本地构建产物上传）
- **微信小程序**：本阶段仅保证后端 API 经 HTTPS 就绪可调用（合法域名配置与提审发布属 v2 / MP-01）
- **PC 端不上**——`php/public/pc` 预构建产物弃用，从本阶段范围移除

覆盖需求 DEPLOY-01..06（DEPLOY-05 中"PC 端可访问"按本次决策移除，仅剩 H5/Admin/下单流程）。源码小改允许、大改禁止（保持上游可同步）。
</domain>

<decisions>
## Implementation Decisions

### 执行模式（用户明确的最高优先级约束）
- **D-00:** 服务器部署**全部由用户手工执行**——Claude 不直连生产服务器（服务器还跑着 fastcrm 等生产业务，部署有风险，用户要求亲自掌控）— **Reversibility:** — 用户原话："服务器的部署都写成脚本放在 scripts 目录里，我来执行部署。服务器的部署有一定的风险，尽量由我来手工完成。"
  - **交付物形态**：所有服务器端操作固化为 `scripts/` 目录下的脚本 + 分步操作手册
  - **脚本质量要求**：幂等（可重复执行不破坏）、前置检查（环境/端口/依赖不满足即拒绝执行）、危险操作需显式确认、每步附验证方法（怎么确认这步成功了）、附回滚说明
  - **敏感信息**：脚本内用环境变量/参数占位（`SERVER_HOST`、`DEPLOY_USER` 等），不写死 IP/密码/密钥；脚本会进 public GitHub 仓库
  - **Claude 的角色**：写脚本、写验证步骤、审阅执行输出排错；**用户的角色**：执行、回贴输出

### 服务器环境（已盘点的事实）
- **D-01:** 阿里云 ECS：Alibaba Cloud Linux 3，8C / 14G RAM / 55G 可用磁盘，Docker 26.1.3 + Compose v2.27.0 已装
- **D-02:** 宿主机 80/443 已被 **Caddy** 占用（托管其他项目）；无宿主机 nginx。fastshop 不得抢占 80/443
- **D-03:** 服务器已有 8 个容器在跑（fastcrm、mongo、uptime-kuma 等），fastshop 全套进独立 compose project + 独立容器网络，天然隔离
- **D-04:** 8080 宿主端口空闲——fastshop nginx 容器绑 `127.0.0.1:8080`（仅本机回环，不对外），与本地开发端口一致

### 入口与 HTTPS
- **D-05:** 入口拓扑：**Caddy 反代 + 自动 HTTPS**。Caddyfile 加一段 `api.shop.everythingisnumber.cn → 127.0.0.1:8080`，Caddy 自动签/续 Let's Encrypt 证书，HTTP 自动跳 HTTPS — **Reversibility:** reversible — 改 Caddyfile 一段即可增删
- **D-06:** 前端 HTTPS 由**阿里云 CDN 层**负责（CDN 加速域名挂免费证书），不进 Caddy

### 域名规划（三级子域，主域 everythingisnumber.cn 已备案）
- **D-07:** `api.shop.everythingisnumber.cn` → 服务器后端（Caddy 反代）— **Reversibility:** costly — 该域名会配进前端构建产物、未来微信小程序合法域名白名单；更换需重新构建前端 + 改微信后台
- **D-08:** `h5.shop.everythingisnumber.cn` → CDN → OSS bucket `h5-shop-yang`（H5 静态站）
- **D-09:** `admin.shop.everythingisnumber.cn` → CDN → OSS bucket `admin-shop-yang`（Admin 静态站）
- **D-10:** DNS：api 子域 A 记录 → 服务器公网 IP；h5/admin 子域 CNAME → 阿里云 CDN 分配的 CNAME

### 跨域
- **D-11:** 前端（CDN 域名）调 API（api 子域）必然跨域 → 在 fastshop nginx 层配置 CORS 响应头（允许 h5/admin 两个源），**部署层配置实现，不改源码**；优先尝试复用上游自带 CORS 中间件配置项（如有），不够再 nginx 层补足

### 部署流水线
- **D-12:** 代码上服务器走 **rsync 直传**（不依赖国内→GitHub 的不稳定链路）；排除 `.git/`、`node_modules/`、本地 `.env*`；日常更新同法增量 — **Reversibility:** reversible — 随时可换 git 流水线（仓库 public 可直拉）
- **D-13:** 数据库**全新安装向导**初始化（不搬本地测试数据）；店铺配置在服务器后台重新设置
- **D-14:** Admin/H5 生产构建在**本地 Mac** 完成（vite build / uniapp build:h5），产物上传 OSS；服务器不装 Node
- **D-15:** OSS 上传用 `ossutil64`，凭证**预配置于 `~/.ossutilconfig`**（或命名 profile），部署命令与任何入 git 文件**不内联 AccessKey**；endpoint `oss-cn-beijing.aliyuncs.com`
- **D-16:** CDN 缓存刷新用 `aliyun cdn RefreshObjectCaches --profile everything --region cn-beijing`（CLI 凭证已有）

### 生产加固（DEPLOY-06 + Phase 1 延期项并入）
- **D-17:** `APP_DEBUG=false`、安装向导完成后锁定（install.lock）、nginx 屏蔽 `/install` 路径
- **D-18:** 生产 compose override 修复 Phase 1 延期项：D-02（pecl redis 锁版本）、D-03（nginx API 正则锚定 `^/(api|adminapi|im)(/|$)`）、IN-01（去掉弱口令缺省回退，改必需环境变量）、IN-02（收紧 docroot PHP 执行范围）、IN-03（Redis requirepass）
- **D-19:** 生产环境 MySQL/Redis 端口**不绑宿主机**（容器内网访问）；调试时按需临时 `docker compose exec`

### 微信小程序（本阶段边界）
- **D-20:** 仅保证 `api.shop.everythingisnumber.cn` HTTPS 就绪可被小程序调用；合法域名配置与提审发布留 v2

### Claude's Discretion
- 生产 nginx 站点配置的具体写法（在 Phase 1 `docker/nginx/default.conf` 基础上改：去掉 PC/mobile/admin 静态服务、补 CORS、屏蔽 install）
- rsync 脚本的具体形式（shell 脚本 / Makefile / 文档命令序列）
- OSS 静态网站托管的细节配置（默认首页、404 回退 index.html 支持 SPA history 路由）

</decisions>

<canonical_refs>
## Canonical References

**Downstream agents MUST read these before planning or implementing.**

### 需求与范围
- `.planning/REQUIREMENTS.md` — DEPLOY-01..06 需求定义（DEPLOY-05 按本阶段决策移除 PC 端）
- `.planning/ROADMAP.md` — Phase 2 Goal 与 Success Criteria（PC 相关条目按本阶段决策调整）

### Phase 1 可复用资产与延期项
- `.planning/phases/01-mac-docker/deferred-items.md` — D-02/D-03 延期项（本阶段修复）
- `.planning/phases/01-mac-docker/01-REVIEW.md` — IN-01..03 生产加固项（本阶段实施）
- `.planning/phases/01-mac-docker/01-SECURITY.md` — 威胁登记表，生产暴露形态（T-01/T-04/T-05）在本阶段真正落地修复
- `docker-compose.yml` / `docker-compose.override.yml` — Phase 1 base/override 分层，base 直接复用
- `docker/nginx/default.conf` — Phase 1 nginx 配置，生产改造的起点
- `docker/php/Dockerfile` + `docker/php/zz-dev.ini` — PHP 镜像；生产需新增生产 ini（zz-dev.ini 不进生产）

### 部署参照
- 用户既有项目的部署命令模式（ossutil64 cp + aliyun cdn RefreshObjectCaches）——已在讨论中提供，凭证走配置文件

</canonical_refs>

<code_context>
## Existing Code Insights

### Reusable Assets
- `docker-compose.yml`（base，环境无关）：五服务编排，生产直接继承
- `docker/php/Dockerfile`：PHP 8.3-FPM 镜像定义（生产复用，按 D-18 锁 pecl redis 版本）
- `php/.example.env`：生产 `.env` 模板来源（DB/REDIS 指向容器服务名，`APP_DEBUG=false`）
- `php/public/install/`：安装向导，全新初始化服务器数据库用

### Established Patterns
- compose base/override 分层：生产新建 `docker-compose.prod.yml`（或 override 变体），不污染本地 override
- 队列 worker 容器复用 php 镜像跑 `queue:listen`（D-19 下生产常驻）

### Integration Points
- Caddyfile（宿主机 Caddy，pid 3740494）：新增 api 子域反代段——**服务器上唯一的宿主机改动点**
- 阿里云 OSS bucket：`admin-shop-yang` / `h5-shop-yang`（已存在）
- 阿里云 CDN：两个加速域名待创建（或已有则复用），profile `everything`

### 前端构建注意点
- Admin `.env.production`：`VITE_REQUEST_URL_PREFIX=/adminapi`、`VITE_BASE_URL=https://api.shop.everythingisnumber.cn`
- Uniapp `.env.production`：`VITE_API_URL=https://api.shop.everythingisnumber.cn`、`VITE_API_PREFIX=/api/`
- H5 history 路由需要 OSS/CDN 的 404 → index.html 回退配置
- `php/public/pc`、`php/public/mobile`、`php/public/admin` 预构建产物**不部署**（前端全部走 OSS）

</code_context>

<specifics>
## Specific Ideas

- "只将后端部署在服务器上，前端所有的静态页面都部署在阿里云的 OSS，用 CDN 来转发" —— 用户明确的部署形态
- "PC 端现在暂时不上" —— PC 从本阶段移除
- OSS bucket 命名既定事实：`admin-shop-yang`（Admin）、`h5-shop-yang`（H5）
- CDN 刷新命令模式：`aliyun cdn RefreshObjectCaches --profile everything --region cn-beijing --ObjectPath '<url>'`

</specifics>

<open_items>
## 执行前需提供

- **服务器 SSH 连接**：由用户自备（脚本内用 `SERVER_HOST`/`DEPLOY_USER` 等变量占位，用户执行时注入）——Claude 不需要也不应持有服务器直连凭证。
- **DNS 解析操作权**：api 子域 A 记录、h5/admin 子域 CNAME 需用户（或其 DNS 控制台）配置。
- **AccessKey 轮换（建议）**：部署用的 AccessKey 曾以明文出现在对话中，建议部署完成后在阿里云控制台轮换。
</open_items>

<deferred>
## Deferred Ideas

- PC 端商城上线（用户明确"暂时不上"）——后续按需加回，届时需启用 `php/public/pc` 或重新构建
- 微信小程序合法域名配置 + 提审发布 → v2（MP-01）
- 微信支付对接 → v2（PAY-01）
- 备份策略与监控告警 → v2（OPS-02；服务器已有 uptime-kuma 可接入）
- 上游同步工作流 → v2（UPSTREAM-01）

</deferred>

---

*Phase: 2-服务器 Docker 化部署*
*Context gathered: 2026-09-19*
