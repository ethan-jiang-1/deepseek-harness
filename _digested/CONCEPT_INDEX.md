# Concept Index · DSH 核心概念词典

这份索引汇总关键架构术语（特别是容易引发“架构歧义”的术语）的「引入家」（定义归属专题），供读者与维护者快速路由。跨专题引用这些概念时，以对应引入家与 [`canon/GLOSSARY.md`](./canon/GLOSSARY.md) 为准。

| 概念 | 归属专题（引入家） | 核心定义要点 |
|---|---|---|
| Seam | capability-seams | 三角色（Definition, Provider, Consumer）齐全的可替换能力 |
| Core Service | system-overview | 连 `ctx.<key>` 都不设的进程级库，或无替代实现的单例服务 |
| Plugin Tree | plugin-system | 由一系列插件组成、通过 `ctx` 协作的运行时结构 |
| Isolate Realm | two-tree-runtime | 插件的独立隔离运行域，同一 key 在此范围内单例 |
| Fiber | two-tree-runtime | 定义插件生命周期与状态机的基础单元 |
| Patch/Bundle | plugin-system/composition | 层叠与配置计算的原子单位 |

*注：本页是供读者与 agent 快速路由的概念索引，不由 `verify.mjs` 强制扫描或约束；承重术语的原文逐字核验由 [`canon/GLOSSARY.md`](./canon/GLOSSARY.md) 与 `verify.mjs` 的 `checkCanonQuotes` 机制承载。*
