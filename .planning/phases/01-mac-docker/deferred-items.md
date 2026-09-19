# Deferred Items — Phase 01 (mac-docker)

执行期发现的**范围外**问题记录（按 deviation scope boundary 规则不修复，仅登记）。

## 01-02 执行期

### D-01: 上游 Admin 源码存在失效导入（vite dep-scan 报错，非致命）

- **发现于:** 01-02 Task 1（Admin dev server 启动）
- **现象:** vite 依赖扫描阶段 esbuild 报错：`src/views/link/LinkSelect.vue:63` 导入 `@/views/shop/shop/src/SelectShop.vue` 无法解析（路径中 `shop/shop/src/` 疑似上游笔误）。dev server 正常启动并服务（5173 返回 200、HMR client 就绪），仅在实际导航到该组件时才会暴露。
- **为何不修:** 该文件是 git 跟踪的 Tigshop 上游源码，受**源码冻结**最高约束保护；且属 pre-existing 问题，非本任务改动引入。
- **建议:** 记录备查，待上游修复或 milestone 评估（如需使用该页面功能再单独评估）。
- **证据:** `/tmp/gsd02-admin-dev.log` 中 vite:dep-scan 错误段。
