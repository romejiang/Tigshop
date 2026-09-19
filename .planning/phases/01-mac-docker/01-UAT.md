---
status: testing
phase: 01-mac-docker
source: [01-VERIFICATION.md]
started: 2026-09-19T18:25:00+08:00
updated: 2026-09-19T18:25:00+08:00
---

## Current Test

number: 1
name: Admin 浏览器登录 + HMR 确认（DEV-03）
expected: |
  登录页样式正常（Element Plus 加载）；登录成功进入后台首页；保存后浏览器无刷新热更新
awaiting: user response

## Tests

### 1. Admin 浏览器登录 + HMR 确认（DEV-03）

expected: |
  浏览器打开 http://localhost:5173/，用 admin / admin123456 登录后台；
  编辑 view/Tigshop-Admin/src/views/ 下任一页面可见文案并保存，观察浏览器无刷新热更新后改回。
  登录页样式正常；登录成功进入后台首页；保存后浏览器无刷新热更新。
result: [pending]

### 2. Uniapp H5 热更新 + 微信开发者工具预览（DEV-04）

expected: |
  ① 浏览器打开 http://localhost:3000/mobile，确认首页渲染且 DevTools Network 中 /api/ 请求
  指向 localhost:8080 且 200；修改 src/pages/ 任一页面文案观察热更新后改回；
  ② 微信开发者工具导入 view/Tigshop-Uniapp/dist/dev/mp-weixin（appid 选「测试号」，
  项目设置勾选「不校验合法域名」）。
  H5 渲染正常、热更新生效；微信开发者工具首页渲染且真实请求 localhost:8080/api 成功。
result: [pending]

### 3. 注册 → 浏览 → 下单 → 后台管理 UAT 闭环（DEV-05 走通部分）

expected: |
  ① 后台（http://localhost:5173 或 http://localhost:8080/admin/）admin/admin123456 登录，
  可直接使用 pure.sql 自带 4 个已上架演示商品（或自建商品上架）；
  ② PC 端 http://localhost:8080 注册新账号（过滑块行为验证；短信验证码从
  docker compose exec redis redis-cli -n 1 KEYS '*mobileCode*' 找到对应 key 后 GET 取值）；
  ③ 浏览商品详情 → 加入购物车 → 提交订单；
  ④ 后台订单管理确认订单可见且金额/商品正确。
  注册成功、订单提交成功（支付通道属 v2，生成待支付订单即达成）、后台可见该订单。
result: [pending]

## Summary

total: 3
passed: 0
issues: 0
pending: 3
skipped: 0
blocked: 0

## Gaps
