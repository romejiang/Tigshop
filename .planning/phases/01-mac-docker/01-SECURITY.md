---
phase: "01"
slug: "mac-docker"
status: verified
# threats_open = count of OPEN threats at or above workflow.security_block_on severity (the blocking gate)
threats_open: 0
asvs_level: 1
created: "2026-09-19"
register_origin: retroactive-stride
---

# Phase 01 — Security

> Per-phase security contract: threat register, accepted risks, and audit trail.
>
> **本阶段性质：本地 macOS Docker 开发环境编排，零 Tigshop 源码改动（源码冻结已验证）。**
> PLAN 文件无 `<threat_model>` 块，本登记表由 retroactive-STRIDE 模式追溯构建（`register_authored_at_plan_time: false`）。
> 范围纪律：仅评估本阶段 Docker/env 资产引入或实质改变的攻击面；仅生产暴露才成立的威胁按约束记为 CLOSED-by-deferral，证据链移交 Phase 2 / DEPLOY-06。

---

## Trust Boundaries

| Boundary | Description | Data Crossing |
|----------|-------------|---------------|
| 宿主机 ↔ Docker 容器网络 | MySQL/Redis 经宿主端口暴露 | DB 数据、缓存、验证码 —— 已绑 127.0.0.1 |
| LAN ↔ nginx :8080 | 全网卡绑定（有意：真机调试） | HTTP 流量、admin 后台会话 —— 弱口令本地风险 |
| 仓库 ↔ 凭据文件 | `.env` 系列含 JWT 密钥、DB 口令 | 机密 —— 全部 gitignored 且未跟踪 |
| 构建期 ↔ 外部依赖 | PECL/Docker Hub 拉取扩展与镜像 | 供应链 —— 部分版本漂移（已接受/延期） |

---

## Threat Register

| Threat ID | Category | Component | Severity | Disposition | Mitigation | Status |
|-----------|----------|-----------|----------|-------------|------------|--------|
| T-01 | Spoofing | docker-compose 弱默认 DB 口令（root123456/tigshop123456 缺省回退） | 生产 High / 本地 Low | deferred → Phase 2 (DEPLOY-06)；本地 127.0.0.1 缓解 | `docker-compose.yml:31,34`；override 绑定 | closed |
| T-02 | Info Disclosure | MySQL/Redis 宿主端口局域网暴露 | Medium | mitigate：绑定 127.0.0.1 | `docker-compose.override.yml:24,28`；实测 `127.0.0.1:3307/6380` | closed |
| T-03 | Info Disclosure | nginx 8080 全网卡绑定 + 弱 admin 口令 | Low | accept（有意真机调试决策） | `docker-compose.override.yml:7`；PLAN 已记录；Phase 2 另行设置 | closed |
| T-04 | EoP / RCE | nginx `location ~ \.php$` 允许 docroot 任意 PHP 执行（upload-RCE 末环） | 生产 High / 本地 Low | deferred → Phase 2 (DEPLOY-06) | `docker/nginx/default.conf:39-45`；REVIEW IN-02 | closed |
| T-05 | Info Disclosure / Tampering | Redis 无认证 | 生产 Medium / 本地 Low | deferred → Phase 2；本地 127.0.0.1 缓解 | `docker-compose.yml:46-49`；REVIEW IN-03 | closed |
| T-06 | Tampering（供应链） | `pecl install redis` 未锁版本，构建不可复现 | Low | deferred → Phase 2（D-02 登记） | `docker/php/Dockerfile:11`；deferred-items.md D-02 | closed |
| T-07 | Tampering（供应链） | 基础镜像 minor tag 漂移（php:8.3-fpm 等） | Low | accept（REVIEW IN-04，Info 级） | `docker/php/Dockerfile:4` | closed |
| T-08 | Info Disclosure | nginx API 路由正则未锚定结尾吞 `/img/*` | Low | deferred → Phase 2（D-03 登记） | `docker/nginx/default.conf:29`；deferred-items.md D-03 | closed |
| T-09 | Info Disclosure | php/.env 凭据（JWT 密钥、DB 口令）经 git 泄漏 | Medium | mitigate：gitignored + 未跟踪 | `php/.gitignore:2`；`git check-ignore` 命中；`git ls-files` 确认未跟踪；DEBUG=false | closed |
| T-10 | Tampering | 安装向导重放（重复安装覆盖库） | Medium | mitigate：install.lock + .env 守卫 | `php/install.lock` 存在（untracked）；重访 step=1 返回「已安装」 | closed |
| T-11 | Info Disclosure | 前端 .env.development 泄漏密钥 | Low | mitigate：仅本地 URL 无密钥 + gitignored | 两文件全文仅 `localhost:8080` URL；check-ignore 命中 | closed |
| T-12 | EoP | queue 容器默认 root 运行（runtime/log 属主 root） | Low | accept（本地开发标准形态；生产加固属 Phase 2） | `docker-compose.yml:18-26` 无 user 指令 | closed |

*Status: open · closed — 全部 closed，无 open。*
*Severity: critical > high > medium > low — 仅 open 且 ≥ workflow.security_block_on (high) 者计入 threats_open。本表 high 形态（T-01/T-04）均仅生产暴露成立，本地 CLOSED-by-deferral。*
*Disposition: mitigate（已实施）· accept（记录风险）· deferred（移交 Phase 2，不违反源码冻结——修复点全在本阶段自有资产或 Phase 2 新增资产）*

---

## Accepted Risks Log

| Risk ID | Threat Ref | Rationale | Accepted By | Date |
|---------|------------|-----------|-------------|------|
| AR-01 | T-03 | nginx 全网卡绑定为真机调试有意决策；弱 admin 口令仅本地，Phase 2 另行设置 | user (PLAN 记录) | 2026-09-19 |
| AR-02 | T-07 | 基础镜像 minor tag 漂移属 Info 级，本地开发影响可忽略 | adjudicated | 2026-09-19 |
| AR-03 | T-12 | 容器 root 运行是本地开发标准形态；生产加固在 Phase 2 | adjudicated | 2026-09-19 |

*生产暴露型威胁（T-01/T-04/T-05）的高严重度形态不属本地验收范围，移交 Phase 2 / DEPLOY-06，见 deferred-items.md D-02/D-03 与 01-REVIEW.md IN-01/02/03。*

---

## Security Audit Trail

| Audit Date | Threats Total | Closed | Open | Run By |
|------------|---------------|--------|------|--------|
| 2026-09-19 | 12 | 12 | 0 | gsd-security-auditor (retroactive-STRIDE) |

---

## Sign-Off

- [x] All threats have a disposition (mitigate / accept / transfer / deferred)
- [x] Accepted risks documented in Accepted Risks Log
- [x] `threats_open: 0` confirmed
- [x] `status: verified` set in frontmatter

**Approval:** verified 2026-09-19
