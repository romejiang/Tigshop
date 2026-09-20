---
status: testing
phase: 02-docker
source: [02-VERIFICATION.md]
started: 2026-09-20T13:49:04Z
updated: 2026-09-20T13:49:04Z
---

## Current Test

number: 1
name: 按 scripts/README.md 第 0-9 章完整执行部署
expected: |
  每章「预期输出」与实际一致；10-up/20-install/30-verify 退出码均为 0，30-verify 七项全 PASS
awaiting: user response

## Tests

### 1. 按 scripts/README.md 第 0-9 章完整执行部署（控制台准备→DNS→preflight→push-code→起栈→安装→验证→Caddy→前端发布）
expected: 每章「预期输出」与实际一致；10-up/20-install/30-verify 退出码均为 0，30-verify 七项全 PASS
why_human: D-00 交付模型——全部服务器/云端操作由用户手工执行，Claude 不直连生产；手册可执行性只能由照做一遍验证
result: [pending]

### 2. scripts/acceptance-checklist.md 五组 25 条逐条勾选
expected: 全部打勾：服务器侧（30-verify 全 PASS + HTTPS 200 + 证书链）、前端侧（双域名 200 + 深链 200 + 无 CORS 报错）、CORS 实测（双源精确回显单 ACAO + 非法源无 ACAO）、业务链路（注册→下单→后台见单）、队列与防护（OrderCancelJob 1 分钟观察 + install 404 + 已安装守卫 + 无堆栈 + 可调试四命令）
why_human: 清单即 UAT 载体，覆盖 DEPLOY-02..06 的全部运行时验收面
result: [pending]

### 3. 部署与验收全部通过后执行 README 第 13 章 AccessKey 轮换
expected: 阿里云控制台轮换曾明文出现的 AccessKey，更新 ~/.ossutilconfig 与 aliyun --profile everything 凭证；轮换后重跑 oss-upload.sh 与 cdn-refresh.sh 前置检查仍通过
why_human: 凭证轮换是控制台手工操作，且只有用户知道明文暴露过的那把 Key
result: [pending]

## Summary

total: 3
passed: 0
issues: 0
pending: 3
skipped: 0
blocked: 0

## Gaps
