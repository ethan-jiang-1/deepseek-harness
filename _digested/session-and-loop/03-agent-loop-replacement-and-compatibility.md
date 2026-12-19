# `dsh-agent` 与 `dsh-agent-loop`：换 loop 的半径

> **为什么单独有这一页**：总览里常说「`agent-loop` 也是一个可替换的插件」，但真要动手换驱动或写一个面向 `Agent` 接口的消费者时，立刻会面临一个实际问题：**到底哪些东西属于“驱动无关的稳定合同”（谁都可以依赖）、哪些只是默认 `ReactLoopAgent` 的私有实现（换了 loop 就不再成立）？** 如果划不清这条界线，要么消费者偷偷绑死默认 loop 导致不可替换，要么自定义驱动漏维护投影和信封把前端和持久化一起弄坏。本页专门划出**可替换性的精确半径**与兼容义务清单。
>
> 源码核验入口：`packages/core/agent/src/index.ts` `AgentRegistry` / `AgentFactory`、`packages/core/agent/src/types.ts` / `runtime-types.ts` `Agent`、`packages/core/agent-loop/src/agent.ts` `ReactLoopAgent`、`packages/core/agent-loop/src/index.ts` `AgentLoop`、`packages/core/session-data/src/data.ts` `SessionDataService`。

运行时消费者面向 `dsh-agent` 的 `Agent` 与 `AgentFactory` 编程；composition、demo 和测试包可以显式选择默认 `dsh-agent-loop`。

![产品面对 ctx.agents](./figures/factory-radius.svg)

## 接口在 agent，驱动在 loop

`ctx.agents` 是 `AgentRegistry`（`dsh-agent`）。它跟踪活着的 agent，提供 process-local initiator（`AsyncLocalStorage`），但不实现 turn。创建全部委托给 `AgentFactory`（`packages/core/agent/src/index.ts`），三个入口方法如下：

- `createAgent(ownerCtx, options)` — 调用方提供 `sessionId`；先经 `ctx.sessionData.create()` 建立可写 `SessionData`，再用 `ctx.sessions.prepare(data, { mode: 'create' })` 构造未进入 store 的 Session，随后在 `initializeAgent()` 内铸造 `agentCtx`、flush 未落盘后缀、进入并公布 `session/created` → setup 窗口 → 同步 commit → `AgentRegistry.enter()` 与 `announce()` 发出串行 `agent/created { agent, source: SessionStartSource, signal? }`（`SessionStartSource = 'startup' | 'resume' | 'clear' | 'compact'`，`packages/core/agent/src/runtime-types.ts`）。这条 session-start 边是第一个允许提交启动输入的扩展点，且逐 agent 只发一次（重复 announce 抛错）；真正的 turn 由 waking input 驱动。
- `resume(ownerCtx, options)` — 先确认已挂载 `ctx.sessionPersistence`，再在 `resumeWith()` 中经 `ctx.sessionData.open(id, { mode: 'write', signal })` 取得写所有权、读回日志并补写落盘崩溃中断 turn 的 synthetic closers（由 `PersistedSessionDataService.openWrite()` 执行，写所有权最先取得以排除同 id 并发 resume），随后用 `ctx.sessions.prepare(data, { mode: 'restore' })` 构造 Session、`data.flush()` 落盘 resume 标记并交给 `initializeAgent()`（`packages/core/agent-loop/src/index.ts`）。底层持久化 seam `ctx.sessionPersistence` 只提供 `create` / `open` / `flush` / `stat` / `list`（`packages/session/session-persistence/src/index.ts`），`SessionStore.prepare(data, options)` 只消费可写 `SessionData`。
- `createFromData(ownerCtx, data, options)` — 接管调用方已获取且尚未构造 Session 的可写 `SessionData`（例如由 `parentData.fork(childId, { at, meta })` 产出的子会话数据），调用 `ctx.sessions.prepare(data, { mode: options.mode })` 并在失败与 agent teardown 时负责 `data.close()`：`mode: 'create'` 按 `startup` 公布，`mode: 'restore'` 在未取消时先 flush resume 标记并按 `resume` 公布。

默认 loop 插件 `AgentLoop`（`packages/core/agent-loop/src/index.ts`）将其 `createAgent`、`resume`、`createFromData` 保持为 **`private`** 方法，在 `[Service.init]()` 时通过私有 `factory` 槽位调用 `ctx.agents.setFactory(this.factory)` 注册。所有外部调用方统一走 `ctx.agents.create()`、`ctx.agents.resume()` 与 `ctx.agents.createFromData()`（`ctx.agentLoop.create(id, options?, meta?)` 保留为直接委托 `ctx.agents.create()` 并返回裸 `Agent` 的便捷包装）。没有 factory 时，`ctx.agents.create` / `resume` / `createFromData` 抛出 `no agent factory registered (load an agent-loop plugin)`（`createFromData` 抛错前会先关闭传入的 `data`）。ACP 等消费者对着 `ctx.agents` 编程，不需要导入 `ReactLoopAgent`。

`AgentLoop.Config` 只有 `maxParallelToolCalls` 为现行配置字段；声明式 `agents` 配置项已标注 `@deprecated` 并在启动时忽略（非空值每次加载输出一条 warning，引导改由应用插件经 `ctx.agents` 编程式创建/恢复），`agent-loop/config-start-failed` 事件与 launcher identity 上下文值均不存在。

`Agent` 句柄的字段、驱动方法和生命周期语义由 `dsh-agent` 的公开接口定义。`agent.ctx` 是该 agent 的注册 scope；工具、提示词和监听器在这里登记即可获得 agent-local 生命周期，不应依赖 `ReactLoopAgent` 的私有 `kick` / `turn` / `step`。

## setup 窗口

`CreateAgentOptions.setup` 在铸造 `agentCtx`、进入 `SessionStore` 并完成 `session/created` 之后运行——`Session` 在 setup 期间已发布并接受实时事件，而 `Agent` 保持在 `AgentRegistry` 之外直到 setup 完成（`packages/core/agent/src/index.ts` 的 `CreateAgentOptions.setup`、`packages/core/agent-loop/src/index.ts` 的 `initializeAgent()`）。这里只组合 preset 的 isolate 服务行、scoped 工具等贡献，不驱动 agent。setup、同步 `commit()` 失败或 owner disposal 会回滚 scope 而**不**公布 `agent/created`，且已提交的 Session 事件仍保留在存储中（`resume` 保留 pending inbox 输入，`ResumeAgentOptions.setup`）；若后续 `agent/created`（session-start 边）监听器失败，已开始的 `session/created` / `agent/created` 通知会分别由配对的 disposed 通知收束。

`ownerCtx` 是 `create()` / `resume()` / `createFromData()` 调用方的 fiber，不是 factory 自己的注册 ctx。所有权跟调用方走。

## 兼容现有 surface 的义务

替换驱动必须：

1. 实现 `AgentFactory` 全部三个方法（`createAgent`、`resume`、`createFromData`，并在失败与 teardown 时关闭接管的 `SessionData`）以及公开 `Agent` 接口，用 `ctx.agents.setFactory()` 注册唯一 factory。
2. 保持 session 生命周期和日志语义：turn / step、模型可见输入、tool call / result 与 `request/header` 仍可从同一日志重建。
3. 按 Cordis `Events` 的声明合并（`packages/core/agent/src/runtime-types.ts`）与 `AgentEventDispatch` / `AgentSubjectEvent`（`packages/core/agent/src/dispatch.ts`）声明的 mode 和 agent scope 派发实时事件；尤其不能把 waterfall 与 serial 互换。
4. 从 `session.deriveMessages()` 取得请求历史；「实际 LLM 请求可对回日志」由 `request/header` 与 surface 事件的记录机制承担。
5. **维护 session state 与 projection**：状态单元由 `ctx.sessionData` 的 State Map（`SessionStateRegistry`）按 `init(header, inheritedEventCount)` / `apply` 折叠驱动，视图发布与停止单元语义（`ProjectionSnapshot` 的 `meta` / `error`）由 `ctx.sessionProjections` 负责。替换 loop 必须确保构造出的 `Session` 绑定活跃 `ctx.sessionData` 并正常公布 `session/created` 与 `session/event`，否则毁坏客户端状态。
6. **按成本定价的 session 读意图**：`session.events` 数组读取不存在；`packages/core/session/src/session.ts` 暴露 `seq`（O(1) 长度）、异步 `readEvents(fromSeq?, toSeqExclusive?)` 与（经 `@deepseek-ai/dsh-session-data` 合并的）`readonlyView()`；旧的三个同步事件读 `eventAt(seq)`、`snapshotEvents(fromSeq?, toSeqExclusive?)`、`ownEvents()` 均带 `@deprecated`（现存逻辑可不迁移，禁止新增调用；见 [`2026-09-09-deprecate-synchronous-session-event-reads`](../../.agents/notes/implemented/architecture/2026-09-09-deprecate-synchronous-session-event-reads.md)）——替换 loop 的消费者与驱动不得假设 `session.events` 存在，新代码也不应新增同步事件读。
7. **满足当前世代的规范信封**：写入的事件必须遵守当前格式的信封规则——五类 surface（`system/message`、`user/message`、`assistant/message`、`tool/result`、`developer/message`）必需 `surfaceOp`，log-only 事件不得带 surface 字段，`assistant/message` 禁带 `sourceEventSeqs`；system prompt 必须作为 `system/message` surface 节点（首条为节点 0），不写进 `request/header`（规则与权威见 [`04-session-format-generations-and-migrations.md`](./04-session-format-generations-and-migrations.md) 与 [`01-session-event-map.md`](./01-session-event-map.md)）。

满足这些接口后，渲染面、按 `agent.ctx` 登记的插件与人类 command 无需知道私有驱动结构。

## 组合与包依赖

默认 profile 由 [`packages/bundle/base/cordis.patch.yml`](../../packages/bundle/base/cordis.patch.yml) 的 `agent-loop` 行挂载 `@deepseek-ai/dsh-agent-loop`，相应安装依赖在 [`packages/bundle/base/package.json`](../../packages/bundle/base/package.json)。替换默认驱动必须一起替换组合行并确保新包可由 profile 解析。

其它包是否直接依赖默认 loop，以各自 `package.json` 和 import 为准；`scripts/gen-module-graph.ts` / `pnpm gen-doc-graphs` 可生成源码依赖索引。测试为了组装真实驱动而声明的 devDependency 不会扩大运行时 `Agent` 接口。

替换半径因此由三部分组成：公开 factory / agent 接口、日志与 `agent/*` 语义、默认 profile 的组合行。私有 loop 方法和测试装配不属于兼容接口。
