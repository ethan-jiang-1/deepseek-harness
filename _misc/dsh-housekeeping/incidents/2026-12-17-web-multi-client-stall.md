# 2026-12-17 · 全局 Web 多客户端假死

## 现象

- 两阶段：早期洪水（CPU 100–250%、内存爬到 2.5–4G、HTTP 变慢）；后期堵死（CPU 回落个位数、HTTP 全超时、`web.log` 静默）。
- 决定性指标：inspector 9230 问 `process._getActiveRequests().length` = 7689（正常个位数）。

## 根因

- 会话树大（当时 63 项目组 / 2816 会话目录 / 3.3G）× `findLog` 每次调用全树遍历 × 30–55 条客户端轮询 × libuv 默认 4 线程池 → fs/zstd 请求淤塞 → 堆被等待队列撑满。

## 应对

- 已做：启动永久带 `UV_THREADPOOL_SIZE=64`（12-18 起的重启都带）；会话树按 [`../01-session-tree-cleanup.md`](../01-session-tree-cleanup.md) 瘦身（12-18 清到 677 目录/400M）；三个临时插件处置（auto-continue 禁用、skill-filesystem `watch: false`、dimagent `requestImageBudgetCount: 20` 本地补丁）。
- 方向（根治，上游未落地）：`findLog` 缓存/索引化；会话头读取有界化 + 并发上限；token 跨重启持久化。本地 walk-memo 原型曾存 `stash@{0}`，**第一项已于 12-22 落地为正式提交 `7303cb6406c`**（并发合并 + 300ms absent 记忆，8 个行为测试，新代码 100% 覆盖），发版升级全局包后生效。

## 状态

- 缓解（2026-12-18）：清树 + 线程池后未见复发；连接数仍需控制（关闲标签）。
- 完整取证与处置清单：[`../../dsh-global-launch.md`](../../dsh-global-launch.md) 第九节（唯一权威）。
