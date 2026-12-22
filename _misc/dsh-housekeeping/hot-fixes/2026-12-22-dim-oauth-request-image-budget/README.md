# 2026-12-22 · `@arcships/dsh-dim-oauth` 图片预算计数手补

- **目标与版本**：`~/.dsh/profiles/web/node_modules/@arcships/dsh-dim-oauth/lib/index.js`（打包产物，单行 minified），插件版本 **0.2.2**，全局 dsh 0.3.0-rc.4。
- **改动内容**：`installProfile` 的 profile 对象内 `requestImageBudgetCount` 手补为 `20`。同对象内其余值为上游原值（`requestImagePixelBudget: 2048*2048`、`requestImageMaxBytes: 1MB`、`maxRequestImageBytes: 20MB`，未动）。**上游原值未留存**（打补丁时覆盖丢失）；重装插件 `@arcships/dsh-dim-oauth@0.2.2` 后 grep 同名键即可重新推导。
- **原因**：DimAgent 上游未修（原始数值会放大图片相关请求成本/触发限流，详见 [`../../../dsh-global-launch.md`](../../../dsh-global-launch.md) 第九节“临时插件处置”）。
- **恢复（revert）**：插件目录内把 `requestImageBudgetCount:20` 改回上游值；或整体重装该插件（`dsh` 升级流程会覆盖本补丁——**每次插件升级后需重打**）。
- **丢弃条件**：上游发布修复后，升级插件即自然丢弃本补丁。
