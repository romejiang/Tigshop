---
schema_version: 1
open_count: 1
waived_count: 0
fixed_count: 0
total_count: 1
last_updated: 2026-09-19T01:21:08.803Z
---

# Broken Windows Ledger

> Cross-phase defect register. With `workflow.windows_enforce` enabled, `/gsd-ship` blocks while `open_count > 0`.
> Waive with `gsd-tools windows waive <id> "<reason>"` (reason required).
> Mark fixed with `gsd-tools windows fixed <id>`.

| id | phase | kind | file | line | description | status | reason | recorded_at | resolved_at |
|----|-------|------|------|------|-------------|--------|--------|-------------|-------------|
| 1 | 01 | deviation | .planning/config.json |  | 新增 git.allow_default_branch_commits=true：branching_strategy=none 下 sequential 主树提交的 sanctioned 豁免（01-01 Rule 3） | open |  | 2026-09-19T01:21:08.803Z |  |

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
  }
]
````
