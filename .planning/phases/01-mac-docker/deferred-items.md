# Deferred Items — Phase 01 (mac-docker)

执行期发现的**范围外**问题记录（按 deviation scope boundary 规则不修复，仅登记）。

## 01-02 执行期

### D-01: 上游 Admin 源码存在失效导入（vite dep-scan 报错，非致命）

- **发现于:** 01-02 Task 1（Admin dev server 启动）
- **现象:** vite 依赖扫描阶段 esbuild 报错：`src/views/link/LinkSelect.vue:63` 导入 `@/views/shop/shop/src/SelectShop.vue` 无法解析（路径中 `shop/shop/src/` 疑似上游笔误）。dev server 正常启动并服务（5173 返回 200、HMR client 就绪），仅在实际导航到该组件时才会暴露。
- **为何不修:** 该文件是 git 跟踪的 Tigshop 上游源码，受**源码冻结**最高约束保护；且属 pre-existing 问题，非本任务改动引入。
- **建议:** 记录备查，待上游修复或 milestone 评估（如需使用该页面功能再单独评估）。
- **证据:** `/tmp/gsd02-admin-dev.log` 中 vite:dep-scan 错误段。

## 01-REVIEW 移交（代码评审成立项）

### D-02: `pecl install redis` 未锁版本（WR-02）

- **发现于:** 01-REVIEW
- **现象:** `docker/php/Dockerfile:11` 每次构建拉 PECL 最新 redis 扩展，构建不可复现。
- **为何不修:** 本地开发无功能影响；重建镜像打断当前可用环境。Phase 2 生产镜像构建时锁定（如 `redis-6.1.0`）。

### D-03: nginx API 路由正则未锚定结尾（WR-03）

- **发现于:** 01-REVIEW
- **现象:** `docker/nginx/default.conf:29` 的 `^/(api|adminapi|im)` 前缀命中 `/img/...` 等路径，缺失文件被 rewrite 进 PHP 而非静态 404（上游伪静态原文的照抄缺陷）。
- **为何不修:** 本地开发无实际影响（仅缺失文件的 404 形态差异）。Phase 2 改为 `^/(api|adminapi|im)(/|$)`。
