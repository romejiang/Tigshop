---
schema_version: 1
open_count: 3
waived_count: 0
fixed_count: 0
total_count: 3
last_updated: 2026-09-22T19:35:48.616Z
---

# Broken Windows Ledger

> Cross-phase defect register. With `workflow.windows_enforce` enabled, `/gsd-ship` blocks while `open_count > 0`.
> Waive with `gsd-tools windows waive <id> "<reason>"` (reason required).
> Mark fixed with `gsd-tools windows fixed <id>`.

| id | phase | kind | file | line | description | status | reason | recorded_at | resolved_at |
|----|-------|------|------|------|-------------|--------|--------|-------------|-------------|
| 1 | 01 | deviation | .planning/config.json |  | 新增 git.allow_default_branch_commits=true：branching_strategy=none 下 sequential 主树提交的 sanctioned 豁免（01-01 Rule 3） | open |  | 2026-09-19T01:21:08.803Z |  |
| 2 | 260923-4p7 | unrun-verify | scripts/dev.sh |  | 危险门 down --volumes 的「已确认（输入 YES）」执行分支故意未实测——会真实清除 fastshop_mysql-data/redis-data 与本地已安装态（计划 Task 2 红线）；仅拒绝路径已实测 | open |  | 2026-09-22T19:35:48.519Z |  |
| 3 | 260923-4p7 | deviation | scripts/README.md |  | 预先存在的未暂存改动把 .env.deploy 模板占位符写成明文口令（DB/Redis 口令与后台管理员口令为同一弱口令；值不在此复述）；本次提交已绕开，但改动仍在工作树，勿用 git add -A 带上 | open |  | 2026-09-22T19:35:48.616Z |  |

````json
[
  {
    "id": 1,
    "kind": "deviation",
    "phase": "01",
    "file": ".planning/config.json",
    "line": null,
    "description": "新增 git.allow_default_branch_commits=true：branching_strategy=none 下 sequential 主树提交的 sanctioned 豁免（01-01 Rule 3）",
    "status": "open",
    "reason": "",
    "recorded_at": "2026-09-19T01:21:08.803Z",
    "resolved_at": null,
    "milestone": null
  },
  {
    "id": 2,
    "kind": "unrun-verify",
    "phase": "260923-4p7",
    "file": "scripts/dev.sh",
    "line": null,
    "description": "危险门 down --volumes 的「已确认（输入 YES）」执行分支故意未实测——会真实清除 fastshop_mysql-data/redis-data 与本地已安装态（计划 Task 2 红线）；仅拒绝路径已实测",
    "status": "open",
    "reason": "",
    "recorded_at": "2026-09-22T19:35:48.519Z",
    "resolved_at": null,
    "milestone": null
  },
  {
    "id": 3,
    "kind": "deviation",
    "phase": "260923-4p7",
    "file": "scripts/README.md",
    "line": null,
    "description": "预先存在的未暂存改动把 .env.deploy 模板占位符写成明文口令（DB/Redis 口令与后台管理员口令为同一弱口令；值不在此复述）；本次提交已绕开，但改动仍在工作树，勿用 git add -A 带上",
    "status": "open",
    "reason": "",
    "recorded_at": "2026-09-22T19:35:48.616Z",
    "resolved_at": null,
    "milestone": null
  }
]
````
