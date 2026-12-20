# Bounded Delegation with Fresh and Forked Subagents · 有界委派：fresh 与 fork

> 本页回答：一次委派到底隔离了什么、fork 继承了什么、one-shot 与 continuable 差在哪、统一命名后的控制面（`send_message`/`list_agents`/`wait_agent`/`interrupt_agent`）的边界规则是什么？工具描述里的选择语义（什么时候用）见 [`selection/01`](../primitive-selection/01-per-primitive-usage-sentences-from-tool-descriptions.md)；seam 的 provider 结构、catalog 投影与 host Queue/Steer 交付见 [`subagent-provider`](../../capability-seams/subagent/01-subagent-provider.md) 与 [`subagent-catalog`](../../capability-seams/subagent/02-subagent-catalog.md)，本页不重复。

> 源码核验入口：`docs/subsystems/subagent.md`、`packages/subagent/subagent/src/`（`types.ts`/`index.ts`/`manager.ts`/`activation.ts`/`child-agent.ts`/`depth.ts`）、`packages/subagent/tool-subagent/src/index.ts`、`packages/subagent/tool-subagent-control/src/`、`packages/subagent/subagent-fork-in-process/src/`、`packages/bundle/base/cordis.patch.yml`、`packages/bundle/web-app/presets/cordis.patch.yml`。

## 读完你能回答

- 一次委派隔离了什么，fork 到底继承了哪一段历史？
- one-shot 与 continuable 由什么决定，什么时候需要 `send_message`？
- `send_message` / `interrupt_agent` / `list_agents` 各自的作用半径到哪为止？

## 心智模型

一句话：**child 是一个 durable Session，加至多一个进程内 Activation。**

- Session 是事实：日志、header、`parentSession`、深度都在里面；Activation 只是驻留期，`settled` 只释放它——所以已结算的 child 仍可冷恢复。
- 一次委派分三步：服务侧校验能力与准备参数（深度解析、descriptor 快照、权限捕获、目录解析与 fork 截取点记录）→ 本地声明 `continuable: true` 的 provider 由 `SubagentManager` 统一承担容量占位、异步读取父历史前缀（仅当 `inheritsParentContext: true`）与 child 创建 → 外部 provider 才调用 `provider.start()`；冷恢复不走 provider。
- 工具面在 child 创建窗口内按父 preset 重建，权限在第一个 `await` 之前捕获——child 的工具面与父几乎相同，而权限是启动那一刻的快照。

## 为什么是这个形状：设计考量

**设计理由（取自 note，历史快照已标注）**：①`ctx.subagents` 是具名 provider 注册表而不是单执行器——同一会话里进程内 spawn 与进程外后端可以共存（`.agents/notes/archived/feature/2026-06-21-subagent-capability-seam.md`，已归档）。②continuable 的形态是「一个 durable Session + 至多一个进程内 Activation」：Activation 只是 residency epoch，可跑多个 FIFO turn、按树根共享容量池，但不是请求/结果/取消边界；Agent inbox 是唯一 turn FIFO（`.agents/notes/archived/feature/2026-07-28-continuable-subagent-conversations.md`，已归档）。③fork 的种子在创建时固化，回报是 provider 侧前缀复用；任何 child-only 的 prompt 节或工具 schema 排在继承历史之前都会毁掉复用——所以 fork 行与 spawn 行只在 `provider`/`toolName` 上不同（`.agents/notes/archived/architecture/2026-08-10-fork-children-stay-one-shot.md`，已归档）。

## 一次 start 与 provider 能力

seam 的角色分工、`SubagentStartRequest` 的四个能力旗标（`agentOptions` / `agentPreset` / `outputSchema` / `depthLimit`）、本地 provider 仅声明 `continuable: true` 与 `inheritsParentContext`（由 `SubagentManager` 统一建立子代理）而外部 provider 实现 `start()`、以及冷恢复不走 provider 的完整解剖归 [`../capability-seams/03`](../../capability-seams/subagent/01-subagent-provider.md)；本页只记驾驶座后果：多个具名 provider 共存，缺能力旗标即 `UNSUPPORTED_CAPABILITY` 拒绝；provider 卸载阻断新 start、不撤销已接受的 run；每个 child 拿新的 flat scope。

## fork 继承什么：balanced completed-turn 前缀

![fork 种子与 inheritedEventCount 边界](./figures/fork-seed.svg)

`ForkInProcessProvider`（`packages/subagent/subagent-fork-in-process/src/index.ts`）本身只声明 `readonly continuable = true`、`readonly inheritsParentContext = true` 以及能力位（`agentPreset: false`），不自行构造 `seed`。fork 种子的构造统一由 `SubagentManager` 承担（`packages/subagent/subagent/src/manager.ts` 的 `startLocalNamed` 与 `materializeTracked`）：准入阶段对 `currentProvider().inheritsParentContext` 捕获父会话当前偏移 `forkAsOf = parent.session.seq`；物化阶段通过 `await create.parent.session.readEvents(SessionLogOffset(0), create.forkAsOf)` **异步读取**父历史前缀，再执行 `forkEvents.findLast(event => event.type === 'turn/end')?.seq` → `inheritedEventCount = SessionLogOffset(forkAt + 1)` → `forkEvents.slice(0, inheritedEventCount)`——**到含最后一个 `turn/end` 的全量事件前缀**（不是消息投影），seq 即数组下标（append contract）保证从 seq 0 起合法，并连同 `meta: { ...create.meta, isSeeded: true }`、`inheritedEventCount`、`parentSource` 一并传给 `agents.create()`。三个边界事实：

1. **无已完成 turn → `forkAt` 为 `undefined`**，不传 `seed`，child 的 `header.isSeeded` 为 `false`、`inheritedEventCount` 为 `0`，等价 fresh spawn（`packages/subagent/subagent/src/manager.ts`，`materializeTracked`）；
2. **in-flight turn 被排除**因为它 unbalanced、无法作为合法子会话重放（seed 只接受从 seq 0 连续、lossless JSON、到最后一个 `turn/end` 闭合的平衡前缀，`packages/subagent/subagent-fork-in-process/README.md:36`、`docs/subsystems/subagent.md`）；
3. **快照是一次性的**：`SubagentManager` 在创建时捕获并固化前缀，写入 child 自己的 durable transcript（并在继承前缀后附带 `session/end-seed` 边界标记），后续冷恢复重放该固化前缀，不再重 fork 父的更新历史（`packages/subagent/subagent-fork-in-process/README.md:12`、`:82`、`:142`）；父的后续 turn 不进种子，新消息仍可经 `send_message` 到达 child（没有 live context sharing）。

推论与边界：

- **`Session.inheritedEventCount` 是 fork 谱系边界**：catalog 投影忽略 offset 以下事件；descriptor 权威读子会话自己的后缀，身份投影 last-wins 折叠（`docs/subsystems/persistence.md`；`packages/subagent/subagent/src/catalog.ts`）；
- **继承的只是对话历史**：「The seed carries conversation history only: the child still gets a fresh tool scope and none of the parent's authority.」（`packages/subagent/subagent-fork-in-process/README.md:32`）；
- **KV Cache 前缀复用是显式设计**：base 的 fork 行省略模型选择，让 provider/model 与父一致、继承历史保持前缀复用资格（`packages/bundle/base/cordis.patch.yml` 的 `id: tool-subagent-fork`，背景见 `.agents/notes/archived/architecture/2026-08-10-fork-children-stay-one-shot.md`）。细粒度条件（`subagent-fork-in-process/README.md:117`-`120`）：同 provider/model 下 child 可复用**字节一致**的继承前缀；structured output、generated-SDK、路由变更或冷恢复时重放的历史 descriptor 覆盖会使继承历史**之前**的前缀失效，之后的历史 append-only。parent-delivery child 的结果回传指引（「Your final answer is delivered automatically if your parent is still online… If your last action is a message to your parent, the completion notice omits your final answer…」）经 `withResultDeliveryGuidance` 追加在**继承历史之后**的 initial user task 里，保持前缀字节稳定（`packages/subagent/subagent/src/continuation-messages.ts:83`-`96`）。

测试旁证：`subagent-fork-in-process.spec.ts:78`（seeds every completed parent turn through the last turn/end）、`:122`（forking mid-turn excludes the open turn）、`:168`（child 无自己的消息时不返回种子里的父输出）、`tool-subagent-control.spec.ts`（fork child 里 send_message 定义与排序字节一致）。

## 深度与谱系：嵌套边界

深度是双字段取大（`packages/subagent/subagent/src/depth.ts:28`-`36`）：`max(header.delegationDepth ?? 0, options.subagentDepth ?? 0)`——**持久 header 是单调 floor**，运行时值只能加深不能降（resume 后的 child 不能伪装 top-level）。child 深度 = parent + 1（`packages/subagent/subagent/src/child-agent.ts:50`-`55`）；超 `maxDepth` 抛 `SubagentDepthError`。seam 独占这两个字段（loop 不读不写）。

**上限有三层，默认值是关键驾驶座事实**：

| 层 | 来源 | 默认 |
|----|------|------|
| Host 设置 `maxDepth` | volatile 配置 | **1**——默认不允许多级嵌套（`packages/subagent/subagent/src/index.ts`） |
| 工具行 `maxDepth` | `number` 或 `'provider-managed'` | 省略 → Host 默认 1；`0` 禁止委派；`'provider-managed'` 不发 cap、递归预算归 child runtime（codex/claude-code 的 on-demand bundle 行即配 provider-managed，`packages/subagent/subagent-codex/cordis.patch.yml:9`；配置面 `packages/subagent/tool-subagent/src/index.ts`） |
| 请求级 `request.maxDepth` | 调用侧绝对上限 | 需 `depthLimit` 能力（`docs/subsystems/subagent.md`、`:113`） |

**没有显式的"禁止再委派"检查**——嵌套完全由深度预算控制：默认 maxDepth=1 时，depth-1 子代理再委派得 depth-2 > 1 的 `SubagentDepthError`（`packages/subagent/subagent/tests/continuation.spec.ts`）。

child 的 session header 由 `childSessionMeta`（`packages/subagent/subagent/src/child-agent.ts`）构建：`cwd`（= 父 header cwd）、`agentPreset`（显式选择或从父 **live scope chain** 读而非 header——防父切换后冷恢复 child 重建出错误工具集）、`parentSession`、`origin: 'subagent'`（仅导航分类，descriptor 才是 mode 权威）、`delegationDepth`；仅当 `SubagentManager.materializeTracked` 实际传入 fork 种子时，再附加 `isSeeded: true`（`childSessionMeta()` 不接收 `isSeeded` 参数）。Workspace 继承经 cwd：同目录即同 Workspace（membership 要求 header 的 canonical cwd 等于 workspace 目录，`packages/workspace/workspace/src/types.ts`）；lineage trace 按 `parentSession` 递归向上（`packages/session-query/session-query/src/tracing.ts`）。

`SubagentRuntime.listDescendants` 递归读各级 catalog，稳定前序；不可读分支只停该支（`corrupt`/`unavailable`）；每行带 catalog parent 与 root-relative depth（`docs/subsystems/subagent.md`）。

## 权限与工具面：child 拿到什么

**工具面经 preset join 全量重建**：`applyChildComposition`（`packages/subagent/subagent/src/child-agent.ts`）在 child 创建窗口内完成组合——未指定独立 `agentPreset` 时通过 `agentPresets.composeFrom(childCtx, parent.ctx)` 加入父 preset（**没有这个 join，child 看到的是空工具注册表**），再注册固定 `subagent:delegation` 上下文声明（冷恢复历史 descriptor 时才重放其中的 `persona` / `toolFilter`）。`tool-subagent` 本身不提供 per-child 的工具过滤配置 → 省略 `agentPreset` 的子代理看到与父相同的模型可见工具集（subagent、subagent_fork、workflow、todo、goal 等全部在内）——能不能用另算（见 goal authority；preset 级白名单见 [`composition/03`](../preset-composition-and-contract-placement/03-worker-profiles-and-the-only-narrowing-lever.md)）。

**权限在第一个 await 之前捕获**（`packages/subagent/subagent/src/child-agent.ts:249`-`256`）：

- `permissionPreset` 仅继承 auto/danger-full-access 的身份；`sandboxMode` 只捕获父 session 的**显式**沙箱覆盖（不捕部署默认、不捕一次性授权）；`approvalPolicy` 钉死 `'never'`；以 `source: 'delegation'` 事件写入 child 日志、位于 fork seed **之后**（新 policy 覆盖旧 seed 状态）；冷恢复只重放已持久事件、不重捕获；
- 每个 Auto child 调用**独立审查**（`parentSession` + 创建 prompt + 认证消息；low/medium/high 见 `.agents/notes/implemented/feature/2026-08-28-auto-review.md`）；
- child 还被注入 `SUBAGENT_DELEGATION_CONTEXT` runtime-context（`packages/subagent/subagent/src/child-agent.ts`）：「your permission scope was fixed when you were started and cannot be widened from inside this session — operations that require approval are rejected automatically… state the limitation in your reply」。

## 一次委派一种形态：managed activation 与统一命名

`dsh-tool-subagent` 的 Config 包含 `provider` / `toolName` / `modelSelection` / `modelDiscovery` / `agentOptions` / `agentPreset` / `allowedAgentPresets` / `maxDepth`（`packages/subagent/tool-subagent/src/index.ts`，`Config`）。工具描述自述现行语义：

> This tool starts an independently managed subagent and immediately returns its name. If you are still online when it finishes, the runtime automatically delivers its completion notice. The notice includes the final answer unless the child sent you a message just before finishing.
>
> —— `packages/subagent/tool-subagent/src/index.ts:228`

紧随其后的是按 provider 声明二选一的分支（`:229`-`:231`）：provider 声明 `readonly continuable = true` 时「Use `send_message` to steer it while running or continue its conversation after it finishes.」，否则「This backend does not accept follow-up messages.」。**continuable 因此是 provider 的 `continuable: true` 声明，不是每次调用的开关**：本地 `spawn` / `fork` 声明 `readonly continuable = true` 并由 `SubagentManager` 统一建立与管理，进程外后端只实现 `start()`。

组合层事实：

| 组合 | subagent（spawn） | subagent_fork（fork） |
|------|-----------------|---------------------|
| base bundle | `provider: spawn`、`toolName: subagent`（`packages/bundle/base/cordis.patch.yml` 的 `id: tool-subagent`） | `provider: fork`、`toolName: subagent_fork`（`packages/bundle/base/cordis.patch.yml` 的 `id: tool-subagent-fork`，保 KV 前缀） |
| web preset | 同上 + `modelSelection: true`、`modelDiscovery: true`（`packages/bundle/web-app/presets/cordis.patch.yml` 的 `id: tool-subagent`） | 同上、不加模型选择（`id: tool-subagent-fork`） |
| codex / claude-code | **不在 preset**：由 on-demand bundle 提供（`ON_DEMAND_BUNDLES`，`packages/util/official-bundles/src/bundles.ts`，按需安装档位，与 `OPTIONAL_BUNDLES` 不同）。bundle 各插一行 `tool-subagent`：`provider: codex`/`claude-code`、`toolName: subagent_codex`/`subagent_claude_code`、`maxDepth: provider-managed`（`packages/subagent/subagent-codex/cordis.patch.yml:1`-`9`） | — |

**可写接口**（`packages/subagent/tool-subagent/src/index.ts:235`-`274`）：`{"name": "audit-refs", "description": "审计引用行号", "prompt": "打开下列文件核对每条 path:line……（自包含：fresh 不共享本对话上下文）"}`——`description` 是必填的 3-5 词显示标签，`name` 可选（小写字母开头，仅含小写字母/数字/连字符，最多 32 字符，同创建者下唯一；`lead` 保留给根会话；省略按 `agent-1`、`agent-2`… 自动编号）；`provider`/`model`/`reasoning_effort` 仅组合开启 `modelSelection` 时出现（`modelDiscovery: true` 则另注册共享 `list_subagent_models`，二者与 `subagent-model-selection-settings` 配合）；`agent_preset` 仅组合声明了可选 preset 时出现。**`tool-subagent` 不接受 `cwd` 参数**——模型侧委派的子代理始终继承调用方的当前工作目录（`cwd` 仅存在于内部 `SubagentStartRequest`，供 Host 代码传自定义目录，`packages/subagent/subagent/src/types.ts`、`docs/subsystems/subagent.md`）。**没有 `run_in_background` 参数**——返回物固定为 `{ kind: 'activation', name }`（`:276`-`:285`、`:358`）。

**本地 child（continuable）**：

- **返回时机**：`startActivation` 在 **inbox 接纳 initial prompt 即返回** `{childId, name, messageId?}`——`messageId` 只在后端有本地 inbox 时存在；不等 turn 开始，也不等消息进 Session log。
- **创建流程**（`packages/subagent/subagent/src/manager.ts`，`startLocal` / `startLocalNamed` / `materializeTracked`）：`assertAdmitting` → reserve 同级唯一 `name` → `trackStartup` → reserve `childId` → `resolveChildDepth` → `resolveChildAgentOptions` 与 `requireInitialModel` → snapshot continuable descriptor（**版本 3**，`packages/subagent/subagent/src/descriptor.ts:48`）→ 首个 await 前 `captureDelegatedPolicyOverrides` →（显式选模型时）`validateModelSelection` → `resolveDirectory` → 对 `currentProvider().inheritsParentContext` 捕获 `forkAsOf = parent.session.seq` → per-child 锁内 `materialize`（若 `forkAsOf` 存在则异步 `readEvents(SessionLogOffset(0), forkAsOf)` 取 `findLast(turn/end)` 切出 seed 并传给 `agents.create`，在 `setup` 中追加 `agent-preset/selected` / `subagent/descriptor` / `model/selection` / delegated policies 并 `workingDirectory.set`）→ `submitMaterialized`（`delivery !== 'caller'` 时追加 `withResultDeliveryGuidance`）→ `establishCatalogChild` 写入 `subagent/catalog`（含 `name`）→ `accept` 启动结算观察；任何失败回滚整个 child 并释放容量槽与 name reservation。
- **持久性**：child 是 durable session（`delivery: 'parent'` 硬依赖 `sessionPersistence`，缺失即 `PERSISTENCE_UNAVAILABLE`，`manager.ts` 的 `requirePersistence`）；settled 只释放 Activation 与 handle，再 `send_message` 走冷恢复。
- **容量**：`maxActiveSubagents` 默认 **8**（volatile，`packages/subagent/subagent/src/index.ts`），`ActivationPool` 槽位按 subagent 树根共享、根与根间隔离（`packages/subagent/subagent/src/activation.ts`）。

**外部执行（one-shot 形态的后端）**：由 provider 的 `start` 承担，service 侧流程是 `expectProvider` → `assertCapabilities` → 深度/schema 校验 → `manager.startExternal` 调用 `provider.start` → 仅当 `delivery === 'parent'` 时保留 name 并写入 external catalog 行（`packages/subagent/subagent/src/index.ts` 的 `startActivation`；`manager.ts` 的 `startExternal` / `startExternalNamed`）；结算映射 `settleRunResult`（`packages/subagent/subagent/src/out-of-process.ts`）返回 `SubagentResult`（本地取消→`stopReason: 'aborted'`，执行异常→`stopReason: 'error'`，正常完成按 `normalizeSubagentDiagnostic(result)` 映射诊断与输出）。这类 backend 不接受后续消息，完成通知给出最终答案；显式后台化与收尾纪律由 `job_*` 工具面承担（见 [`05`](./05-background-jobs-and-wall-clock-schedules.md)）。

**settle notice**（结算通知）：settled 判定（`packages/subagent/subagent/src/manager.ts` 的 `watchLocalSettlement` / `settlementState`）= 未进入 `closing`、无新 `poke` 扰动、且（已有 live failure 或 `inbox.nextTurn` 与 `inbox.nextStep` 均为空）；自然结算前先 `flushFinalState` 并在 `runMaintenance` 空闲窗口内关闭 Activation。通知仅在 activation 曾被 `accepted` 且 `delivery !== 'caller'` 时发出（`manager.ts` 的 `notifySettlement`），向 durable direct parent（`ancestors.at(-1)`）投递一行结算摘要（如 `Background subagent <name> finished and will do no further work unless you send it more.` + `Its closing message:` + 全部非空文本块；若 child 结束前最后一个动作刚好是给直接父发过 `send_message` 且之后无新 input/tool call，则改为 `It sent you a message just before finishing, so its closing message is omitted.`，没有收尾文本时改用 `It left no closing message.`。消息构造在 `packages/subagent/subagent/src/continuation-messages.ts`，`omitClosingText` 切换在 `manager.ts`；source `kind: 'subagent-settled'` / `form: 'notice'` 与 `AgentMessageSource` 刻意区分，「a transcript that merged them would credit the child with words it never wrote」）；投递方式随父状态：idle → queue、运行中 → steer、父自身在 teardown → `parent.inject` 不唤醒；`finishDisposal` 顺序为：处置句柄 → `resident.delete` 与 `releaseSlot` → `notifySettlement` → 发射 `subagent/end` → resolve/reject `result`。

Activation 所有权结构（`packages/subagent/subagent/src/activation.ts` 的 `ActivationBase` 与 `ActivationResource`）：每个 `Activation` 保存 `childId`、`runId`、`provider`、`root`（精确活体树根）、`ancestors`（从根到直接创建者的 `SessionId[]`）、`path`、`delivery`、`result`、`closing`、`accepted`、`maintenance` 以及本地/外部资源句柄；一个 Session 至多一个 live Activation。单个 child 的创建后代独立继续运行，整棵树的统一等待与收尾由 `waitForTreeWork(root)` 与 `drainDescendants([root])` 承担（`packages/subagent/subagent/src/manager.ts`、`packages/subagent/subagent/README.md`）。

## 控制面：send_message / list_agents / wait_agent / interrupt_agent

`@deepseek-ai/dsh-tool-subagent-control` 提供按名字寻址的**整棵 subagent 树**统一控制面（`packages/subagent/tool-subagent-control/src/index.ts`），`subagent:identity` 上下文告诉每个成员自己的树内名字（根为 `'lead'`，后代为从根算起的斜杠路径如 `reviewer/checker`，`names.ts:13`、`subagent/src/index.ts:305`-`314`）：

**`send_message` 是整棵 subagent 树内的按名双向通道**（`packages/subagent/tool-subagent-control/src/index.ts` 的 `sendMessage` 工具注册）：

- **同树任意互发（不再限相邻一跳）**：参数 `agent` 接受 `lead`、全树名字或 Session id，经 `ctx.subagents.resolveName(sender, args.agent)` 解析（`packages/subagent/subagent/src/index.ts` 的 `resolveName`，斜杠路径查不到直接 `AGENT_NAME_NOT_FOUND`）；根与任意驻留 continuable 成员可**跨分支互发**（`packages/subagent/subagent/src/manager.ts` 的 `sendMessage`、`docs/subsystems/subagent.md` 的 tree messaging 契约）。目标运行中 → steer 最近 step；idle → 开新 turn；**absent（settled/冷）→ 仅冷恢复目标自身**：`resolveCreationAncestry` 逐跳验证创建祖先目录直至 live root（祖先本身无需全部驻留）→ 折叠目标非 seed 后缀的 descriptor → 经 `agents.resume()` 重建目标 → 提交等待中的 turn（`manager.ts` 的 `restoreTarget`，不经任何 provider）；
- **消息前缀与归属**：送达消息以 `Agent ${senderName} sent a message: ` 开头（`continuation-messages.ts:71`）+ `AgentMessageSource{kind: 'agent-message', form: 'relay', senderSessionId}`；当子代理给直接父发消息且随后未再调工具/领新输入时，父结算通知省略重复收尾文本（`manager.ts:578`-`580`）；
- 只确认送达（返回 `{messageId}`——inbox id 即回执），不回答案；发给 self、非同树成员、或 non-continuable child 一律拒绝。

**`list_agents` 列出整棵子树的可延续成员**（`packages/subagent/tool-subagent-control/src/list-agents.ts`）：用 `ctx.subagents.rootOf(parent)` 从根递归调用 `listDescendants(root.id)`，返回 `{ name, status, description? }[]`——包含 `lead` 与全部可达的 continuable 后代，one-shot 仍是遍历通路但过滤不列出（`packages/subagent/tool-subagent-control/src/list-agents.ts:33`「One-shot children cannot be continued by send_message」）；路径格式为 `reviewer/checker`，不可读分支在同位置标出 `corrupt`/`unsupported`/`unavailable` 诊断；底层不加载/resume 任何 Agent；`list_agents` 强依赖 `session-projection` 挂载（`packages/bundle/base/cordis.patch.yml` 的 `id: session-projection`）。

**`wait_agent` 等待下一次 inbox 输入**（`packages/subagent/tool-subagent-control/src/wait-agent.ts`）：只等待发给当前精确活体 caller `inbox.nextStep` 的新输入（包括 agent 消息、结算通知、人类 steer），返回 `{ timedOut: boolean }`（`timeout_ms` 10000–3600000，默认 30000）；同一模型工具调用（`rootCallId`）内先前已报告过的待处理消息不会重复触发唤醒。

**`interrupt_agent` 不等待停止（在 shipped `base` / `web-app` 默认关闭）**（`packages/subagent/tool-subagent-control/src/index.ts`；`packages/subagent/subagent/src/manager.ts`）：插件配置 `interrupt` 默认 `true`，但 shipped `base` 与 `web-app` preset 均设 `interrupt: false`（保留服务层 API）。开启时先校验精确活体 caller、禁 self，并核对同树根（`rootOf(caller) === activation.root`）与创建祖先链（`activation.ancestors.includes(caller.id)`）（user authority 走 Host/Remote 会话权限），对 local child 走 `agent.cancel(cause, { keepInbox: true })` 即返回（Activation、未认领 inbox 与后代不受影响）；对 external child 走 `controller.abort()` 并处置整台 Activation。

## 与相邻原语的关系

- **workflow 的 `agent()` 钩子就是 subagent 调用**：每次 `agent()` 经 `ctx.subagents.startActivation({ provider, delivery: 'caller', ... })` 发布 child（[`01`](./01-scripted-workflow-and-sandboxed-fan-out.md) 归属节）；`caller` 投递不进入命名空间也不发 parent 结算通知。
- **agent-teams 直接使用标准 subagent 工具与统一控制面**：开启会话级 `team/mode` 后，teammate 由标准 `subagent` / `subagent_fork` 按 `name` 启动，成员发现与跨分支消息走 `list_agents` / `send_message` / `wait_agent`，`tool-agent-team` 仅叠加 4 个 `team_task_*` 工具（[`06`](./06-persistent-teams-with-a-shared-task-board.md) 与 [`../../experimental/02-agent-teams.md`](../../experimental/02-agent-teams.md)）。
- **goal 工具对子代理可见但操作被 authority 层拒绝**：`hasDirectHumanInput` 显式检查精确活体归属并排除 `header.origin === 'subagent'` 的子会话（`packages/goal/tool-goal/src/authority.ts`，拒绝文案「this goal operation requires a direct human turn on a top-level agent」）；`complete`/`blocked` 另接受 exact goal-round authority（同文件 `completionAuthority`），但 **fork/resume 后 goal 一律 disarmed**（`packages/goal/tool-goal/src/index.ts` 的 `guidance()`；`packages/goal/goal/tests/goal.spec.ts`：fork child 继承 goal 但 `activation: 'disarmed'`）——子代理继承的 goal 永远不会自己跑轮。三道门合起来：子代理实际无法有效操作 goal。

## 常见误解

| 你以为 | 实际上 |
|---|---|
| fork 会持续同步父的新消息 | 种子在创建时固化；父后续轮次不进 child，新消息只能经 `send_message` |
| 子代理继承父的权限、可以在内部提权 | 权限在第一个 `await` 前捕获；运行时上下文明确它「cannot be widened from inside this session」 |
| 深度是「这一层还能再分几层」 | 深度是绝对量，持久 header 是单调 floor；`maxDepth` 是绝对上限，不做预算分配 |
| `interrupt_agent` 会等目标停下来 | 同步返回。local child 只取消当前 turn（keepInbox，Activation 保留）；external child 的 Activation 被整台处置、不可续 |
| one-shot / continuable 是每次调用的参数 | 由 provider 是否声明 `continuable: true` 决定（本地 spawn/fork 声明，外部后端只实现 `start()`），不是调用方开关 |

## 源码入口

| 路径 | 一句话 |
|------|--------|
| `docs/subsystems/subagent.md` | seam 权威文档：能力旗标、start request、本地 continuable 与 fork seed、深度、权限、interrupt、settle notice |
| `packages/subagent/subagent/src/types.ts` | `SubagentStartRequest`/`SubagentCapabilities`/`SubagentProvider` 接口（含 `continuable` 与 `inheritsParentContext`） |
| `packages/subagent/subagent/src/index.ts` | 服务注册、`startActivation`、capability 校验、`maxDepth` 默认 1、`maxActiveSubagents` 默认 8 |
| `packages/subagent/subagent/src/manager.ts` | `SubagentManager`：异步 fork 种子构造（`readEvents` + `findLast(turn/end)`）、物化、`sendMessage` 跨树按名路由、冷恢复不走创建祖先、容量池、`interrupt`、结算与 settle notice |
| `packages/subagent/subagent/src/activation.ts` | `Activation`（`root` / `ancestors` / 资源句柄）与 `ActivationPool` |
| `packages/subagent/subagent/src/child-agent.ts` | `childSessionMeta`、`applyChildComposition`（preset join）、delegated policy 捕获 |
| `packages/subagent/subagent/src/depth.ts` | 双字段深度取大、单调 floor |
| `packages/subagent/subagent/src/descriptor.ts` | 版本 3 descriptor：冷恢复身份，不快照 merge-extensible 字段 |
| `packages/subagent/subagent-fork-in-process/src/index.ts` | `ForkInProcessProvider`：声明 `inheritsParentContext = true`、`continuable = true` 与能力位 |
| `packages/subagent/subagent-spawn-in-process/src/index.ts` | `SpawnInProcessProvider`：声明 `inheritsParentContext = false`、`continuable = true` 与全能力位 |
| `packages/subagent/tool-subagent/src/index.ts` | 工具层：双 provider wording、`name` 命名、无 `cwd` 参数、`modelSelection`/`modelDiscovery`、activation 返回物 |
| `packages/subagent/tool-subagent-control/src/index.ts` | `send_message` / `subagent:identity` / 可配置 `interrupt_agent`（shipped `interrupt: false`） |
| `packages/subagent/tool-subagent-control/src/list-agents.ts` | `list_agents`：全树 continuable 发现与 `name` 路径 |
| `packages/subagent/tool-subagent-control/src/wait-agent.ts` | `wait_agent`：等待下一次 inbox 输入 |
| `packages/goal/tool-goal/src/authority.ts` | goal 权限：检查精确活体归属并排除 `origin: 'subagent'` |
| `packages/bundle/base/cordis.patch.yml` | base 组合：`id: tool-subagent-control`（`interrupt: false`）与 `id: tool-subagent` / `id: tool-subagent-fork` |
| `packages/bundle/web-app/presets/cordis.patch.yml` | web preset：`id: tool-subagent-control` 与 `id: tool-subagent`（开 `modelSelection`/`modelDiscovery`）、`id: tool-subagent-fork`（保持固定路由） |
