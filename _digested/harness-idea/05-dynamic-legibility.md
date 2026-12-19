# 动态可读性（dynamic legibility）：dsh 可以回答，也可以试验

## 问题

静态文档再全，也有两个解决不了的问题：读者不知道**这次运行实际是什么**，以及读者想**验证一个假设**。多数系统此时只能靠人回答。dsh 把这两件事也做成了系统能力。

## 查询面一：`dsh --dump-config` 输出实际运行的树

静态 import 图只说明「可能加载什么」；Profile、Bundle、Patch、realm 与条件表达式共同决定实际拓扑。`dsh --dump-config` 把 boot 会用到的组合按 `applyEntryPatches` 打印出来，且与 boot 共用同一算法，不另写一份会漂移的实现（官方落点：`docs/architecture.md` 与 [`vendor/README.md`](../../vendor/README.md) 本地修改清单第 11 条）。

对读者来说，这是**部署时组合的运行时答案**：不知道哪个 provider 生效，先 dump；问题报告缺最终配置树，常常连复现对象都没描述完整。

## 查询面二：生成目录是合同面的索引

入库生成的 `tool-catalog`、`config-catalog`、`persistence-catalog`、`capability-seams`、`agent-lifecycle`、`tool-execution-pipeline`、`cordis-api` 都是 freshness-gated 的索引；事件矩阵、组合图与模块依赖图另由 `pnpm gen-doc-graphs --print=...` 和 `pnpm run gen-module-graph` 按需生成。它们的作用不是给人通读，而是让「查」成为可靠动作：读者不必记住包清单或事件表，只要知道去哪查。

## 查询面三：`cordis_inspect` 问活运行时

静态索引只覆盖源码平面；运行时可能还有已安装插件、pending fiber、实际服务提供者（service provider）。[`packages/extensions/tool-cordis`](../../packages/extensions/tool-cordis/README.md) 注册**单个统一只读**模型工具 `cordis_inspect`（`packages/extensions/tool-cordis/src/index.ts` 的 `apply()`；`docs/tool-catalog.md`）；变更类能力不暴露给模型工具，持久安装归 `plugin_manager`（历史背景见已归档的 [`2026-07-08-self-referential-cordis-toolset`](../../.agents/notes/archived/feature/2026-07-08-self-referential-cordis-toolset.md)）。

这一只读工具按是否传入 `query` 分两段工作：省略 `query` 时调用 `ctx.cordisInspect.list()` 返回当前所有已注册 Provider、方法名与输入 Schema 目录；传入 `query`（`{ platform: 'host' | 'client', provider, method, input? }`）时调用 `ctx.cordisInspect.query(...)` 向指定 Provider 发起**参数化查询**（`client` 侧需要已连接的浏览器页面）。**负知识**：`cordis_inspect` 严格只读——不能调用业务 `Service` 方法、不能修改配置或执行动态代码；曾有的源码级自省工具 `cordis_inspect_self`、拆分的双工具形态与变更类工具均已退役，运行时发现统一收敛到 `cordis_inspect` 这一目录+查询原语。

它服务的 API 目录不是手写表，而是由源码生成、freshness-gated 的 catalog（`pnpm run verify-cordis-catalog` 与 `pnpm run verify-cordis-inspect-catalog`，均属 `doc-sync`），运行时再与 live runtime 求交集。**读者不是只能读文档，还能问系统「现在有什么、签名是什么」。**

## 查询面四：Session 读意图 API 与 `ctx.sessionData`

会话日志的读取同样有显式定价：异步范围读取 `readEvents(fromSeq?, toSeqExclusive?)` 显式物化冻结窗口，状态聚合通过 `ctx.sessionData`（[`packages/core/session-data`](../../packages/core/session-data/README.md) 的 `ReadonlySessionData` / `SessionData` 与 State Map）或 `ctx.sessionProjections` 增量折叠，`seq` 以 O(1) 读当前事件数；早期同步随机读取 `eventAt(seq)`、`snapshotEvents(from, to)`、`ownEvents()` 现已 `@deprecated`（仅存量未迁移调用保留，新生产代码禁止使用并受 `verify-no-new-deprecated-api-uses` 门禁约束，详见 [`.agents/notes/implemented/architecture/2026-09-09-deprecate-synchronous-session-event-reads.md`](../../.agents/notes/implemented/architecture/2026-09-09-deprecate-synchronous-session-event-reads.md)）。事件 seq 与日志 offset 也分成两个品牌类型（`SessionSeq` / `SessionLogOffset`）：一个指已存在的事件，一个指日志间隙或读取位置，混用会被编译器拒绝（这套读取与数据缝的现行 owner 是 [`docs/subsystems/session.md`](../../docs/subsystems/session.md)、[`packages/core/session/src/index.ts`](../../packages/core/session/src/index.ts) 与 [`packages/core/session-data/src/index.ts`](../../packages/core/session-data/src/index.ts)，早期读意图命名背景见已归档的 [`2026-08-21-session-log-read-intent`](../../.agents/notes/archived/architecture/2026-08-21-session-log-read-intent.md)）。

## 试验面：只读自省 + 程序化 runner + `plugin_manager`

查询之后可以试验。当前试验面收敛为三件套——

- **统一只读模型工具**：`cordis_inspect`（`packages/extensions/tool-cordis/src/index.ts` 的 `apply()`）暴露只读运行时发现；查询纪律写在工具描述里（省略 `query` 先发现 provider、方法与输入 schema，再按目录项精确查询，不能调用业务 Service 或修改运行时）。catalog 生成器拒绝 freshness 漂移，详查避免为完整 API 声明付每请求的账。
- **程序化 runner**：`cordis-host-runner` / `cordis-client-runner` 保留生命周期与浏览器消费者的编程 API，不暴露为模型工具。Host definition 在 fresh vm realm 里求值、拿 context façade（服务访问要声明注入、框架内部隐藏、注册归属 definition 自己的 fiber），但 vm 只防意外全局污染——注入的 fs/shell/network 服务仍有真实权限，**不是安全边界**。
- **持久安装走 `plugin_manager`**：agent 写的持久化安装、审批与 profile 持久化现行合同归 [`packages/boot/plugin-manager/README.md`](../../packages/boot/plugin-manager/README.md)（早期决策背景见已归档的 [`.agents/notes/archived/architecture/2026-09-16-creator-persistent-plugin-management.md`](../../.agents/notes/archived/architecture/2026-09-16-creator-persistent-plugin-management.md)，历史快照）；进程内动态定义仍是进程内的，重启与 resume 不从历史调用重建。

> The vm prevents accidental global pollution; injected filesystem, shell, and network services still have real authority, so it is not a security boundary.
>
> —— `.agents/notes/archived/feature/2026-07-08-self-referential-cordis-toolset.md:16`（已归档，历史快照；当时核验 `687f282e86…`）

`[原文]` 同时要记住它是 **opt-in、bash-equivalent trust**：能自动 install 与「可信」是两件事，这条面也不应进默认产品组合。

## 动态不等于模型面不稳定

一个常见怀疑：运行时动态装卸插件，是否会让每轮 prompt 都变、缓存全废。dsh 的处理是**把「动态变化」和「模型可见变化」分开**：

- 每 step 重新读取插件图，但 prompt section、工具 schema、历史前缀稳定时，重新组装仍得到相同前缀；
- 真正使模型面失效的是变化穿透到请求：工具集改变、section 改写、模型切换、compaction 替换历史；
- `request/header` 快照记录实际生效的请求面，模型可见 ⟺ 已记录由 `SessionEventMap` 的 required-on-read 与 `deriveMessages()` 投影承担。

`[推断]` 这个「动态控制平面（dynamic control plane） vs 稳定模型面（stable model surface）」的区分可以从 DSH 的 turn flow 与 request/header 机制推出；仓库落点见 [`docs/architecture.md`](../../docs/architecture.md) 的 turn flow。它说明 dsh 的运行时动态没有牺牲读者最需要的稳定性——变化有明确的可见边界。

> **Model-visible means logged.** Every model request must be reconstructable from the log. New model-visible inputs require session events.
>
> —— `docs/architecture.md:130`（当时核验 `9c2670d3bc…`）

> The loop builds each request from logged state. `EpochHeader` records call config, ... and records the authoritative returned tool order ... through full `request/header` snapshots. The rendered prompt is derived history — the `system/message` at surface node 0, plus any later system node an `in-history` route appended — so the header and the derived history together make the request reconstructable from the session log.
>
> —— `docs/subsystems/llm-streaming.md:761`（当时核验 `687f282e86…`）

## 结论

静态可读性（[`02`](./02-legibility.md)）解决「知道有什么」；动态可读性解决「这次运行是什么」和「我的假设成不成立」。dump 问组合，生成目录问源码合同，`cordis_inspect` 问活运行时，`readEvents()` / `ctx.sessionData` 问日志与增量状态，`plugin_manager` 安装 bundle 做持久试验。五者合起来，coding agent 就有了一个不需要资深同事在场的问答回路。

`[推断]` 一个可执行的阅读路径是：先看 `dsh --dump-config` 输出的配置树，再追踪 `ctx.provide` / `inject`、Context realm 与 Fiber effect，最后沿 Session event 到 `deriveMessages()` 检查模型实际看到什么。落点分别在 [`docs/architecture.md`](../../docs/architecture.md)、[`docs/cordis-api/context.md`](../../docs/cordis-api/context.md)、[`docs/cordis-api/fiber.md`](../../docs/cordis-api/fiber.md)、[`docs/subsystems/session.md`](../../docs/subsystems/session.md)。

## 证据入口

- [`docs/architecture.md`](../../docs/architecture.md)（第 130 行；model-visible ⟺ logged）
- [`docs/config-catalog.md`](../../docs/config-catalog.md) / [`docs/tool-catalog.md`](../../docs/tool-catalog.md) / [`docs/persistence-catalog.md`](../../docs/persistence-catalog.md)（生成目录实例）
- `pnpm gen-doc-graphs --print=event-producer-consumer`（事件索引）
- [`2026-07-08-self-referential-cordis-toolset`](../../.agents/notes/archived/feature/2026-07-08-self-referential-cordis-toolset.md)（已归档，历史快照；第 12-18 行；早期 inspect 设想、runner 生命周期与进程内存语义，现行模型工具已收敛为单一 `cordis_inspect`）
- [`../../packages/extensions/tool-cordis/README.md`](../../packages/extensions/tool-cordis/README.md) / [`../../packages/extensions/tool-cordis/src/index.ts`](../../packages/extensions/tool-cordis/src/index.ts)（统一只读工具 `cordis_inspect` 的包合同与注册实现）
- [`../../packages/core/session-data/README.md`](../../packages/core/session-data/README.md) / [`2026-09-09-deprecate-synchronous-session-event-reads`](../../.agents/notes/implemented/architecture/2026-09-09-deprecate-synchronous-session-event-reads.md)（`ctx.sessionData`、`readEvents()` 与同步历史读取弃用决定）
- [`docs/tool-execution-pipeline.md`](../../docs/tool-execution-pipeline.md)（工具执行管道）
- [`2026-07-05-reconstructable-requests`](../../.agents/notes/implemented/architecture/2026-07-05-reconstructable-requests.md)（请求面变化与重建）
