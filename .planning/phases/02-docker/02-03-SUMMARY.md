---
phase: 02-docker
plan: 03
subsystem: infra
tags: [deployment, runbook, caddy, cdn, oss, acceptance, docker]

requires:
  - phase: 02-docker
    provides: 02-01 服务器后端部署资产（四件套+六个服务器/链路脚本）与 02-02 前端发布流水线（四个本机脚本）——本手册编排的全部对象
provides:
  - 分步部署手册 scripts/README.md（十三章，D-00 用户执行唯一入口，每步命令+预期输出+验证+回滚）
  - Caddy api 子域反代参考片段 scripts/server/caddy-api-snippet.conf（用户手工并入服务器 Caddyfile）
  - 端到端验收清单 scripts/acceptance-checklist.md（五组 25 条勾选，承载 DEPLOY-02..06 验收面）
affects: [deployment, operations, v2-payment, v2-miniprogram]

actuals:
  tokens: 13000
  tasks: 2
  commits: 2

tech-stack:
  added: []
  patterns:
    - "D-00 手册四件套格式：命令 → 预期输出 → 验证方法 → 回滚"
    - "文档与脚本口径逐字一致约束（同一命令不允许两种写法）"

key-files:
  created:
    - scripts/README.md
    - scripts/server/caddy-api-snippet.conf
    - scripts/acceptance-checklist.md
  modified: []

key-decisions:
  - "执行顺序初版按 must_have 真理（DNS→Caddy→…）；code review CR-01 后经用户批准重排为 DNS→preflight→push-code→up→install→verify→Caddy→前端（见 Deviations）"
  - "Caddy 章节内联 00-preflight 同款 Caddyfile 路径探测命令（systemctl/ps 两分支），并依赖第 3 章 preflight 的输出"
  - "验收清单采用五组结构，可调试（DEPLOY-04）按 plan acceptance 口径并入第五组（队列与防护）"
  - "手册全部口令示例以 <请自行生成> 占位；AccessKey 轮换提醒置手册末尾（第 13 章）；ADMIN_PASS 经 .env.deploy 注入而非命令行内联（WR-03）"

patterns-established:
  - "部署手册章节顺序即执行顺序 + 首屏最高危陷阱置顶（P-01 双 -f）"
  - "验收清单五组勾选模型：服务器侧/前端侧/CORS 实测/业务链路/队列与防护（含可调试）"

requirements-completed: [DEPLOY-02, DEPLOY-04, DEPLOY-05]

coverage:
  - id: D1
    description: "分步部署手册 scripts/README.md：十三章完整覆盖控制台准备→DNS→preflight→push-code→起栈→安装→验证→Caddy（安全置后，CR-01）→前端发布→运维→回滚→排查→密钥轮换"
    requirement: DEPLOY-02
    verification:
      - kind: automated
        ref: "grep 断言：九脚本引用 ALL-SCRIPTS-REFERENCED；六关键串 ALL-KEYS-OK；章节数 14≥10；P-09/P-05/轮换关键词在位；零密钥模式"
        status: pass
    human_judgment: true
    rationale: "D-00 红线——手册可执行性只能由用户照做一遍验证（plan 自带 human-check）；Claude 不直连生产，无法代行"
  - id: D2
    description: "Caddy 反代参考片段 caddy-api-snippet.conf（reverse_proxy 127.0.0.1:8080 + reload 两分支 + DNS 前置）"
    requirement: DEPLOY-02
    verification:
      - kind: automated
        ref: "grep 断言：reverse_proxy 127.0.0.1:8080 与 api.shop.everythingisnumber.cn 均在位；reload 两分支与 dig 前置注释在位"
        status: pass
    human_judgment: true
    rationale: "片段需用户手工并入服务器 Caddyfile 并 reload——HTTPS 签发与 200 探针由 acceptance-checklist 第一组承载"
  - id: D3
    description: "端到端验收清单 acceptance-checklist.md：五组 25 条勾选，含超时关单观察法/CORS 双源+非法源实测/install 防护探针/可调试四命令"
    requirement: DEPLOY-05
    verification:
      - kind: automated
        ref: "grep 断言：25≥15 勾选条目；OrderCancelJob/install/index.php/30-verify.sh/OPTIONS/nonexistent 关键串全在；五组结构"
        status: pass
    human_judgment: true
    rationale: "清单本身即 UAT 载体——部署完成后的逐条勾选就是 human 验收动作（DEPLOY-03/04/05/06 验收面）"

duration: 10min
completed: 2026-09-20
status: complete
---

# Phase 02 Plan 03: 分步操作手册 + Caddy 片段 + 端到端验收清单 Summary

**交付 D-00 的另一半：用户可照做的十三章部署手册（scripts/README.md）+ Caddy api 反代片段（scripts/server/caddy-api-snippet.conf）+ 五组 25 条端到端验收清单（scripts/acceptance-checklist.md），与 02-01/02-02 全部脚本产出逐字对齐，DEPLOY-02/04/05 验收面闭合。**

## Performance

- **Duration:** 10 min
- **Started:** 2026-09-20T11:32:11Z
- **Completed:** 2026-09-20T11:42:32Z
- **Tasks:** 2
- **Files created:** 3

## Accomplishments

- 十三章部署手册：章节顺序即执行顺序（DNS→Caddy→preflight→push-code→up→install→verify→前端发布），首屏 P-01 双 -f 警告置顶，每章命令/预期输出/验证/回滚四件套，九个脚本全部引用，六个域名/bucket 关键串全覆盖
- Caddy 参考片段：三段式头注释 + `reverse_proxy 127.0.0.1:8080` + reload 两分支 + DNS 前置（P-06），用户手工并入服务器 Caddyfile
- 验收清单五组 25 条：服务器侧（30-verify 七项+HTTPS 200+证书链）、前端侧（双域名 200+深链 200+无 CORS 报错）、CORS 实测（双源精确回显单 ACAO + 非法源拒发）、业务链路（注册→浏览→下单→后台见单）、队列与防护（OrderCancelJob 1 分钟观察法 + install 404/已安装双探针 + 无堆栈证据 + 可调试四命令）
- 安全红线全过：零密钥/弱口令字面量（grep 断言），口令一律 `<请自行生成>` 占位，手册末尾 AccessKey 轮换提醒

## Task Commits

1. **Task 1: 分步部署手册 scripts/README.md（DEPLOY-02, DEPLOY-04）** - `e621ee31` (docs)
2. **Task 2: caddy-api-snippet.conf + acceptance-checklist.md（DEPLOY-02, DEPLOY-04, DEPLOY-05）** - `6ed5f559` (docs)

## Files Created/Modified

- `scripts/README.md` - 十三章分步部署手册（401 行），D-00 用户执行唯一入口
- `scripts/server/caddy-api-snippet.conf` - api 子域反代参考片段（含 reload 两分支与 DNS 前置注释）
- `scripts/acceptance-checklist.md` - 端到端验收清单（五组 25 条勾选，覆盖 DEPLOY-02..06）

## Decisions Made

- 执行顺序以 must_have 真理为准（DNS→Caddy→preflight→…），Caddy 置于 preflight 之前：证书签发与服务器作业并行，且 Caddy 章内联了 00-preflight 同款路径探测命令解除顺序依赖（plan action 的章节编号与真理顺序不一致，真理优先）
- 验收清单「可调试」按 plan acceptance 口径并入第五组（队列与防护），保持五组结构
- 手册/清单中用户手工命令与脚本内部写法逐字一致（`CF` 双 -f 别名、`redis-cli -a` 探针、30-verify 引用口径）

## Deviations from Plan

**1. [Rule 4 - 安全/架构，用户已批准] CR-01：手册执行顺序重排——Caddy 公网上线移至安装锁定之后**
- **Found during:** code review（02-REVIEW.md CR-01，跨文件实证：install/index.php:31 守卫形态 + prod.conf `^~ /install` 只挡物理路径）
- **Issue:** 原顺序（DNS→Caddy→…→install）在「起栈完成→安装完成」之间把 `/api/install/index?step=3` 无认证暴露到公网，域名随 CT 日志即可被发现
- **Fix:** 章节重排为 DNS→preflight→push-code→up→install→verify→**Caddy（第 8 章，最后）**→前端发布；install.lock 生成前安装向导仅在服务器回环可达。P-06 子约束（DNS 先于 Caddy）保持
- **Plan 偏差声明：** 02-03-PLAN.md must_have 首条字面顺序（DNS→Caddy→preflight→…）以此重排为准——verify 时该真理按新顺序核对（用户已在本会话批准）
- **Files modified:** scripts/README.md（全章重排 + WR-03 同步修复）
- **Verification:** README 章序断言（Caddy 第 8 章在安装 6/验证 7 之后）+ Task 1 全部 grep 验收断言重跑通过
- **Committed in:** `00c77d51`

**2. [Rule 1 - Bug] CR-02/WR-01/02/05/07/09 等脚本修复随 code review 一并落地**
- 明细与逐条验证证据见 `02-REVIEW.md` 处置记录表（提交 `e622b360`/`99b3c2de`/`32577d17`/`43a94a3b`）

---
**Total deviations:** 2（1 条用户批准的安全重排 + 1 组 code review 修复批次）
**Impact:** 部署安全性显著提升（消灭公网抢跑窗口）；手册/脚本口径保持一致，全部验收断言重跑通过。

## Issues Encountered

- 流程性问题（非计划内容）：orchestrator 两次分派 gsd-executor 子代理均因子代理路由模型配额耗尽（5 小时窗/7 天窗 403）失败且零产出；按执行工作流失败处理的既定恢复路径切换为编排器内联执行，任务本身无阻碍。

## User Setup Required

None - no external service configuration required（所有云端控制台操作已嵌入手册第 1/2 章，由用户按手册执行）。

## Next Phase Readiness

- Phase 2 全部 3 个 plan 的仓库内交付物齐备：用户凭 `scripts/README.md` + `scripts/` 即可完成从控制台准备到端到端验收的全部部署操作（D-00 交付形态完整）
- 待用户实际执行：手册 human-check（通读照做）+ acceptance-checklist 五组勾选——执行中任一不符回贴现象即排错
- DEPLOY-05 共享 ID：02-02 与本 plan 均已完成，标记 Complete 无阻塞
- v2 边界不变：微信支付（PAY-01）、小程序提审（MP-01）、证书自动托管/acme.sh 切换、uptime-kuma 证书监控（OPS-02）

## Self-Check: PASSED

- key-files.created 三文件全部在盘（[ -f ] 验证）
- `git log --grep` 命中 02-03 提交 2 个（e621ee31、6ed5f559）
- 两任务全部 acceptance_criteria 逐条 PASS（脚本引用/关键串/章节数/关键词/零密钥/勾选数/五组结构/Caddy 片段要素/命令口径一致）
- 计划级 verification 三项全过（文件落盘、结构断言、口径抽查）

---
*Phase: 02-docker*
*Completed: 2026-09-20*
