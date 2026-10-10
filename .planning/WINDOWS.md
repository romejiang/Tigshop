---
schema_version: 1
open_count: 5
waived_count: 0
fixed_count: 0
total_count: 5
last_updated: 2026-10-10T10:27:17.703Z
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
| 4 | 260925-2ut | unmet-truth | php/public/ko6TDLzsw6.txt |  | must_have 真理「公网 https://api.shop.everythingisnumber.cn/ko6TDLzsw6.txt 返回 200 且字节一致」尚未成立——本地一次性容器已证明文件与放行生效（200/text-plain/32B），但服务器 push-code 落位、nginx reload 与微信后台点校验受 D-00 约束须由用户手工执行（命令见 260925-2ut-SUMMARY.md「用户手工执行」节与手册第 10 章新节） | open |  | 2026-09-24T18:15:09.383Z |  |
| 5 | 261010-pd9 | unrun-verify | php/app/api/controller/user/Login.php | 187 | 线上端到端验收未执行：忘记密码手机找回发码->填码->下一步应返回 mobile_key；须先经 scripts/deploy-server.sh 部署并重启 php/queue | open |  | 2026-10-10T10:27:17.703Z |  |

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
  },
  {
    "id": 4,
    "kind": "unmet-truth",
    "phase": "260925-2ut",
    "file": "php/public/ko6TDLzsw6.txt",
    "line": null,
    "description": "must_have 真理「公网 https://api.shop.everythingisnumber.cn/ko6TDLzsw6.txt 返回 200 且字节一致」尚未成立——本地一次性容器已证明文件与放行生效（200/text-plain/32B），但服务器 push-code 落位、nginx reload 与微信后台点校验受 D-00 约束须由用户手工执行（命令见 260925-2ut-SUMMARY.md「用户手工执行」节与手册第 10 章新节）",
    "status": "open",
    "reason": "",
    "recorded_at": "2026-09-24T18:15:09.383Z",
    "resolved_at": null,
    "milestone": null
  },
  {
    "id": 5,
    "kind": "unrun-verify",
    "phase": "261010-pd9",
    "file": "php/app/api/controller/user/Login.php",
    "line": 187,
    "description": "线上端到端验收未执行：忘记密码手机找回发码->填码->下一步应返回 mobile_key；须先经 scripts/deploy-server.sh 部署并重启 php/queue",
    "status": "open",
    "reason": "",
    "recorded_at": "2026-10-10T10:27:17.703Z",
    "resolved_at": null,
    "milestone": null
  }
]
````
