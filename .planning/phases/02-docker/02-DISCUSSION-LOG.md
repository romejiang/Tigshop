# Phase 2: 服务器 Docker 化部署 - Discussion Log

> **Audit trail only.** Do not use as input to planning, research, or execution agents.
> Decisions are captured in CONTEXT.md — this log preserves the alternatives considered.

**Date:** 2026-09-19
**Phase:** 2-服务器 Docker 化部署
**Areas discussed:** 服务器环境盘点、域名与 HTTPS 方案、部署流水线与数据初始化、前端产物与入口拓扑（含一次重大架构修正：前端全部改 OSS+CDN、PC 端移除）

---

## 服务器环境盘点

事实收集（用户 SSH 体检脚本输出）：

- Alibaba Cloud Linux 3，8C / 14G RAM / 磁盘 55G 可用
- Docker 26.1.3 + Compose v2.27.0 已装
- **80/443 被 Caddy 占用**（pid 3740494），无宿主机 nginx
- 已有 8 容器：uptime-kuma、fastcrm(server+crontab)、nodepass-master、bark、wxpush、mongo、mongo-express
- 8080 宿主端口空闲

**Notes:** Caddy 的存在直接决定入口方案——复用而非另起 nginx。

## 入口与 HTTPS

| Option | Description | Selected |
|--------|-------------|----------|
| Caddy 反代 + 自动 HTTPS | Caddyfile 加一段反代，自动签/续 LE 证书 | ✓ |
| fastshop 自建 nginx 入口 | 需迁移 Caddy 上现有服务 | |
| 手动证书 | 云厂商下载、自管续期 | |

域名形式初定 shop 子域（后因架构修正改为 api/h5/admin 三级子域）；容器端口 8080（仅 127.0.0.1）。

## 部署流水线与数据初始化

| Option | Description | Selected |
|--------|-------------|----------|
| Git 流水线 | push → 服务器 pull + compose up；受国内→GitHub 链路影响 | |
| rsync 直传 | 不依赖 GitHub 连通性，增量快 | ✓ |
| 混合 | 首次 rsync + 日常 git | |

数据库初始化：全新安装向导（不搬本地测试数据）。GitHub 仓库确认为 public。

**Notes:** 本地领先 origin 22 个提交；选 rsync 是为避开国内访问 GitHub 的不稳定。

## 前端产物与入口拓扑（重大架构修正）

用户主动修正：**"只将后端部署在服务器上，前端所有静态页面都部署在阿里云 OSS，用 CDN 转发；PC 端暂时不上。"**

| Option | Description | Selected |
|--------|-------------|----------|
| 本地构建产物上传 OSS | Mac 已有 Node 环境，服务器零 Node 依赖 | ✓ |
| 服务器上构建 | 服务器装 Node，资源开销大 | |

入口拓扑：第一轮选"多子域分发"（覆盖推荐"单域名路径分发"），架构修正后落定三级子域：

- `api.shop.everythingisnumber.cn` → Caddy → 127.0.0.1:8080
- `h5.shop.everythingisnumber.cn` → CDN → OSS `h5-shop-yang`
- `admin.shop.everythingisnumber.cn` → CDN → OSS `admin-shop-yang`

OSS/CDN 现状：已开通、有 bucket；凭证模式 = ossutil 配置文件 + aliyun CLI `--profile everything`（密钥不落 git）。

小程序范围：仅 API 就绪（合法域名配置与发布属 v2）。

**Notes:** 架构修正使"同子域挂 API 零跨域"决策失效，跨域改由 nginx 层 CORS 头解决（部署层配置）。

## Claude's Discretion

- 生产 nginx 站点配置细节（去静态端、补 CORS、屏蔽 install）
- rsync 脚本形式
- OSS 静态托管细节（SPA history 404 回退）

## Deferred Ideas

- PC 端上线（用户明确暂缓）
- 微信小程序合法域名配置 + 提审发布 → v2（MP-01）
- 微信支付对接 → v2（PAY-01）
- 备份/监控 → v2（OPS-02；服务器已有 uptime-kuma 可接入）

## 执行模式（讨论后用户补充）

**User's choice:** "服务器的部署都写成脚本放在 scripts 目录里，我来执行部署。服务器的部署有一定的风险，尽量由我来手工完成。"

**Notes:** Claude 不直连生产服务器；所有服务器操作固化为 scripts/ 目录脚本（幂等、前置检查、危险确认、可验证、可回滚）+ 分步手册；敏感信息全部变量占位（脚本进 public 仓库）。SSH 凭证由用户自备，Claude 不持有。

## Open Items（执行前需提供）

- 服务器 SSH 由用户自备（脚本变量注入，Claude 不持有）
- DNS 解析配置（用户控制台操作）
- 建议部署完成后轮换 AccessKey（曾在对话中明文出现）
