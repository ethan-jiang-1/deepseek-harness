# Session Lineage and Agent Incarnation · Session 谱系与 Agent 实例

> 本页回答：Session、Agent、Activation、provider 各是什么？冷恢复后哪些身份与边还在、权限属于谁？

> 源码核验入口：`packages/core/session/src/types.ts:95`-`132`、`packages/subagent/subagent/src/{child-agent,manager,list-children}.ts`、`packages/core/agent/src/`。

## 读完你能回答

- Session 谱系与 Activation epoch 各自持久什么？
- 冷恢复之后，哪些边还在、哪些是新长出来的？
- 为什么权限要「持久来源 + 活体来源」同时成立？

## 心智模型

核心判断：**会话是持久的，运行是临时的；冷恢复重建运行，不重建身份。**

- Session 与它的 header（`parentSession`、深度、preset 引用）是持久事实。
- Activation 是运行期驻留；重启后不存在，靠 descriptor 重建一个新的。
- 身份投影 last-wins 折叠；继承前缀的边界由会话自己记着。

编排系统同时使用 Session、Agent、Activation 和 provider。它们不是同一个对象：Session 保存可重建的历史与身份，Agent 是某次运行中的驱动实例，continuable Activation 是一个 Agent 的进程内驻留期，provider 只负责特定创建或传输路径。混淆这些对象会错误理解冷恢复、权限和资源释放。

![Session 谱系与 Agent 实例](./figures/lineage-incarnation.svg)

## 四种身份

| 对象 | 生命周期 | 主要职责 | 能否单独证明当前执行存在 |
|------|----------|----------|----------------------------|
| Session | 持久，可跨进程恢复 | 事件日志、header、`parentSession`、inherited prefix | 否；Session 可以没有 live Agent |
| Agent | 进程内某次 runtime incarnation | inbox、turn loop、工具作用域、实时状态 | 是；但 Agent id 被替换后，旧实例不再授权 |
| Activation | continuable child 的一次驻留 epoch | 持有 `AgentHandle`（或外部 `SubagentRun`）、`root`、`ancestors`、容量槽与结算观察者 | 只证明该 epoch 存活，不改变 child 的 durable Session id |
| Provider | 创建或传输声明 | 声明本地 `continuable` / `inheritsParentContext` 能力（由 `SubagentManager` 统一建立与构造 fork seed），或通过 `start()` 启动外部后端 | 否；冷恢复 continuable child 使用 durable descriptor，不重新调用 provider |

同一 Session 可以经历多个 Agent incarnation 和多个 Activation epoch。`parentSession` 表示持久谱系边，不是 live Agent 引用，也不代表每个 provider 都在同一 host 内创建 Session。

## Session 谱系：向上可持久追溯

in-process child 创建时，`childSessionMeta` 写入父 Session id、工作目录、agent preset、origin 与 delegation depth；当 provider 声明 `inheritsParentContext: true` 且存在已完成父轮次时，`SubagentManager.materializeTracked` 异步通过 `parent.session.readEvents(SessionLogOffset(0), forkAsOf)` 读取前缀并附带 `isSeeded: true`、`seed`、`inheritedEventCount`、`parentSource` 传给 `agents.create()`（`packages/subagent/subagent/src/child-agent.ts`、`manager.ts`）。Session Query 沿 `parentSession` 向上追溯；它检测循环，并在父记录缺失时返回 unresolved parent，而不是把缺失父节点伪造为 live Agent（`packages/session-query/session-query/src/tracing.ts`-`:150`）。

fork 的 inherited prefix 只表示创建时复制到 child 的已完成父历史。父 Session 后续追加的事件不会实时进入 child；continuable 冷恢复读取 child 自己的后缀和 descriptor。因此 lineage、fork seed 和 live parent authority 是三个不同问题。

## Activation：Session 不变，runtime epoch 可更换

continuable Activation 保存 `childId`、`runId`、`provider`、精确活体树根 `root`、创建祖先链 `ancestors`、`path`、`delivery`、执行资源（本地 `AgentHandle`/折叠器或外部 `SubagentRun`/`AbortController`）、`maintenance` 标志与结算句柄（`packages/subagent/subagent/src/activation.ts`）。其中：

- `root: Agent` 绑定该 subagent 树的精确活体根与共享 `ActivationPool`；
- `ancestors: readonly SessionId[]` 按从树根到直接创建者保存验证过的创建祖先链，既用于 `interrupt` 祖先授权（核对同 `root` 且 `ancestors.includes(caller.id)`），也用于 `notifySettlement` 在句柄释放后定位持久 direct parent（`ancestors.at(-1)`）；
- 单个 child 的创建后代独立继续运行，整棵树停机由宿主对精确树根调用 `drainDescendants([root])` 统一收口；
- Activation registry 的 `resident` 是 `SubagentManager` 的进程内表，不写入 Session，新的 Activation 可以复用同一个 child Session id。

child 的投递、释放和处置通过 per-child lock 串行化。`startActivation` 在首个 inbox prompt 被接受后返回 `{ childId, name, messageId? }`（`messageId` 仅本地 backend 有）；创建、持久化、权限捕获或提交失败时回滚 Activation 与容量槽，不返回可用 id（`packages/subagent/subagent/src/manager.ts`）。

## 权限：持久来源与活体来源必须同时成立

委派时，child 的权限覆盖在第一个 await 前从父 Agent 捕获，并作为 `delegation` 事件写入 child Session；其中只继承显式 sandbox override 和允许的 permission preset，approval capability 存在时固定为 `never`（`packages/subagent/subagent/src/child-agent.ts:238`-`:280`）。冷恢复重放这些事件，不重新读取当前父 Agent 的权限。

控制面按操作区分授权半径：冷恢复读取 `resolveCreationAncestry` 沿 `parentSession` 与父 catalog 向上校验直到活体 root（创建祖先不必自身全部在线）；`interrupt_agent` 需要精确 live ancestor（shipped `base`/`web-app` 默认 `interrupt: false`）；`send_message` 经 `resolveName` 支持同棵 subagent 树内**按名跨分支互发**（`packages/subagent/subagent/src/manager.ts`）。一个旧 Agent 即使拥有相同 Session id，也不能替代当前 live Agent 作为活体授权者。

## 冷恢复：不经过原 provider

`send_message` 找不到 live 目标时，continuation manager 先观察持久 Session，确认目标处于同树谱系后，折叠 child 自身后缀中的 descriptor，最后 materialize 新 Activation（`packages/subagent/subagent/src/manager.ts`）。该路径不调用原 provider，也不强制恢复创建链上的中间祖先；descriptor 提供 provider 名、模型参数、历史 persona 和 tool filter，Session 日志提供已捕获的 policy 与对话状态。

这解释了三个常见误读：

1. provider 卸载不会自动撤销已经接受的 one-shot run；
2. child Session 存在不表示 child 当前正在运行；
3. Session resume 重建的是一个新的 Agent/Activation incarnation，不是恢复原来的 JS 对象或原来的 in-memory inbox。

## 外部 provider 不共享同一模型

in-process spawn/fork 可以使用 parent Session、child header、Agent scope 和 Session log 组成上述模型。ACP、Codex、Claude Code、SDK 等外部 provider 的能力旗标、cwd、工具作用域、上下文继承和结果交付由各自 provider 合同定义；不能把它们都描述成同一 host 内的 Agent + Session + inbox 树。跨 provider 的统一抽象是 `SubagentStartRequest` 与能力检查，而不是统一的 runtime incarnation 结构。

## 审查问题

审查一个编排路径时，分别确认：谱系边写入哪个 durable header；当前权限来自哪个事件；哪个对象持有取消和处置责任；授权检查需要 durable parent 还是 exact live Agent；冷恢复依赖 descriptor 还是重新调用 provider；Session、Agent 和 Activation 的 id 是否被错误地当成同一身份。

## 常见误解

| 你以为 | 实际上 |
|---|---|
| 重启后 child 的 Activation 还在 | Activation 不持久；冷恢复重建一个 |
| 冷恢复会重新调用 provider | 不经过任何 provider，从 descriptor 重建 |
| 谱系只看 `parentSession` | 还要看深度与继承前缀边界 |
| 恢复后权限沿用重启前的活体授权 | 活体授权不复存在，需要重新成立 |

## 源码入口

| 路径 | 关注点 |
|------|--------|
| `packages/subagent/subagent/src/child-agent.ts` | `childSessionMeta` 与委派权限捕获（`captureDelegatedPolicyOverrides` / `appendDelegatedPolicyOverrides`） |
| `packages/subagent/subagent/src/activation.ts` | `Activation` epoch（`root` / `ancestors` / 资源句柄）与 `ActivationPool` |
| `packages/subagent/subagent/src/manager.ts` | `SubagentManager`：`startLocal`、`materializeTracked`（异步 fork seed 构造）、同树跨分支 `sendMessage` 与不经 provider 的冷恢复（`restoreTarget`） |
| `packages/session-query/session-query/src/tracing.ts`-`:150` | Session lineage 追溯与循环检测 |
