# 全局实例 · 事故记录索引

**定位**：全局安装版 DSH 的一次性故障的完整记录——现象、根因、处置、遗留。每份文档独立成篇；新事故按 [`_template.md`](./_template.md) 起稿，命名 `YYYY-MM-DD-<slug>.md`。日常启动与假死处置的操作手册见 [`../dsh-global-launch.md`](../dsh-global-launch.md)（第九节是假死处置的主手册）；热补丁与临时补丁的台账见 [`../hot-fixes/README.md`](../hot-fixes/README.md)。

## 升级与配置类

- [`2026-10-25-rc3-upgrade-package-birth.md`](./2026-10-25-rc3-upgrade-package-birth.md)——`0.2.1-rc.3` 升级一日八跑，升级执行包就此诞生。
- [`2026-12-18-rc4-upgrade-red-lights.md`](./2026-12-18-rc4-upgrade-red-lights.md)——rc.4 升级中间态的两类设计性红灯。
- [`2026-12-18-upgrade-config-archaeology.md`](./2026-12-18-upgrade-config-archaeology.md)——升级与配置事件考古（备份名反推的时间线）。

## 运行态类

- [`2026-12-18-web-native-crash-node22.md`](./2026-12-18-web-native-crash-node22.md)——全局 Web 原生崩溃（跑在 Node 22 上）；含 pi-node 前缀陷阱的根治记录。
- [`2026-12-17-web-multi-client-stall.md`](./2026-12-17-web-multi-client-stall.md)——全局 Web 多客户端假死（findLog 全树遍历 × 轮询 × 4 线程池的首次定性）。
- [`2026-12-21-flood-wedge-recurrence.md`](./2026-12-21-flood-wedge-recurrence.md)——洪水型假死复发（缓解措施不根治的验证；复发周期曲线与风暴加速数据）。
- [`2026-12-24-web-heap-oom.md`](./2026-12-24-web-heap-oom.md)——洪水积压的新终局形态：V8 堆 OOM 崩溃（堆天花板 8GB 缓解的首次实战救场）。
- [`2026-12-24-listing-traversal-self-flood.md`](./2026-12-24-listing-traversal-self-flood.md)——清单遍历自持洪水：卡死标签重试 × 全树清单遍历的自持循环（主力驱动源定性；关闭标签即断源）。
- [`2026-12-23-agy-pool-draining.md`](./2026-12-23-agy-pool-draining.md)——agy 池 draining 卡死（"ACP pool is draining" 压缩失败与模型目录为空；与洪水楔死不同源）。

## 清扫类

- [`2026-12-18-session-tree-cleanup.md`](./2026-12-18-session-tree-cleanup.md)——会话树清扫（含双命名形态漏网教训）。
