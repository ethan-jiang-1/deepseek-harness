# Bounded Delegation with Fresh and Forked Subagents · 有界委派：fresh 与 fork

> 本页回答：一次委派到底隔离了什么、fork 继承了什么、one-shot 与 continuable 差在哪、统一命名后的控制面（`send_message`/`list_agents`/`wait_agent`/`interrupt_agent`）的边界规则是什么？工具描述里的选择语义（什么时候用）见 [`selection/01`](../primitive-selection/01-per-primitive-usage-sentences-from-tool-descriptions.md)；seam 的 provider 结构、catalog 投影与 host Queue/Steer 交付见 [`../capability-seams/03-subagent后台与产品provider.md`](../../capability-seams/subagent/01-subagent-provider.md) 与 [`../capability-seams/05-subagent-catalog与host交付.md`](../../capability-seams/subagent/02-subagent-catalog.md)，本页不重复。

> 源码核验入口：`docs/subsystems/subagent.md`、`packages/subagent/subagent/src/`（`types.ts`/`index.ts`/`manager.ts`/`activation.ts`/`child-agent.ts`/`depth.ts`）、`packages/subagent/tool-subagent/src/index.ts`、`packages/subagent/tool-subagent-control/src/`、`packages/subagent/subagent-fork-in-process/src/`、`packages/bundle/base/cordis.patch.yml`、`packages/bundle/web-app/presets/cordis.patch.yml`。

## 读完你能回答

- 一次委派隔离了什么，fork 到底继承了哪一段历史？
- one-shot 与 continuable 由什么决定，什么时候需要 `send_message`？
- `send_message` / `interrupt_agent` / `list_agents` 各自的作用半径到哪为止？

## 心智模型

一句话：**child 是一个 durable Session，加至多一个进程内 Activation。**

- Session 是事实：日志、header、`parentSession`、深度都在里面；Activation 只是驻留期，`settled` 只释放它——所以已结算的 child 仍可冷恢复。
- 一次委派分三步：服务侧做准备（深度解析、descriptor 快照、权限捕获）→ provider 只贡献 seed → manager 做容量占位并创建 child。只有 external provider 的 `start` 才执行；冷恢复不走 provider。
- 工具面在 child 创建窗口内按父 preset 重建，权限在第一个 `await` 之前捕获——child 的工具面与父几乎相同，而权限是启动那一刻的快照。

## 为什么是这个形状：设计考量

**设计理由（取自 note，历史快照已标注）**：①`ctx.subagents` 是具名 provider 注册表而不是单执行器——同一会话里进程内 spawn 与进程外后端可以共存（`.agents/notes/archived/feature/2026-06-21-subagent-capability-seam.md`，已归档）。②continuable 的形态是「一个 durable Session + 至多一个进程内 Activation」：Activation 只是 residency epoch，可跑多个 FIFO turn、等后代时可驻留，但不是请求/结果/取消边界；Agent inbox 是唯一 turn FIFO（`.agents/notes/implemented/feature/2026-07-28-continuable-subagent-conversations.md`）。③fork 的种子在创建时固化，回报是 provider 侧前缀复用；任何 child-only 的 prompt 节或工具 schema 排在继承历史之前都会毁掉复用——所以 fork 行与 spawn 行只在 `provider`/`toolName` 上不同（`.agents/notes/implemented/architecture/2026-08-10-fork-children-stay-one-shot.md`）。

## 一次 start 与 provider 能力

seam 的角色分工、`SubagentStartRequest` 的五个能力旗标、provider 只准备创建 spec 与冷恢复不走 provider 的完整解剖归 [`../capability-seams/03`](../../capability-seams/subagent/01-subagent-provider.md)；本页只记驾驶座后果：多个具名 provider 共存，缺能力旗标即 `UNSUPPORTED_CAPABILITY` 拒绝；provider 卸载阻断新 start、不撤销已接受的 run；每个 child 拿新的 flat scope。

## fork 继承什么：balanced completed-turn 前缀

![fork 种子与 inheritedEventCount 边界](./figures/fork-seed.svg)

fork 种子的构造（`packages/subagent/subagent-fork-in-process/src/index.ts:39`-`55`）：`parent.session.snapshotEvents()` → `findLast(e => e.type === 'turn/end')` → `slice(0, lastEnd.seq + 1)`——**到含最后一个 `turn/end` 的全量事件前缀**（不是消息投影），seq 即数组下标（append contract）保证从 seq 0 起合法。三个边界事实：

1. **无已完成 turn → 种子为 `[]`**，child 等价 fresh spawn（`prepareContinuable` 只在 `seed.length > 0` 时传 seed，`packages/subagent/subagent-fork-in-process/src/index.ts:72`-`78`）；
2. **in-flight turn 被排除**因为它 unbalanced、无法作为合法子会话重放（模块头注释 `:1`-`8`；`docs/subsystems/subagent.md:168` 的 seed 合同只接受 contiguous from seq 0、lossless JSON、balanced 的前缀）；
3. **快照是一次性的**：continuable 的 `prepareContinuable()` 在创建时固化前缀——「The fork prefix is captured ONCE, at creation: it becomes part of the child's own durable transcript, so a later cold resume replays that prefix instead of re-forking the parent's newer history」（`:73`-`75`）；父的后续 turn 不进种子；新消息仍可经 `send_message` 到达 child（没有 live context sharing）。

推论与边界：

- **`Session.inheritedEventCount` 是 fork 谱系边界**：catalog 投影忽略 offset 以下事件；descriptor 权威读子会话自己的后缀，身份投影 last-wins 折叠（`docs/subsystems/persistence.md:139`、`:193`；`packages/subagent/subagent/src/catalog.ts:124`-`126`）；
- **继承的只是对话历史**：「The seed carries conversation history only: the child still gets a fresh tool scope and none of the parent's authority」（`packages/subagent/subagent-fork-in-process/README.md:34`）；
- **KV Cache 前缀复用是显式设计**：base 的 fork 行省略模型选择，让 provider/model 与父一致、继承历史保持前缀复用资格（`packages/bundle/base/cordis.patch.yml:397`-`406`，引 `.agents/notes/implemented/architecture/2026-08-10-fork-children-stay-one-shot.md`）。细粒度条件（`subagent-fork-in-process/README.md:118`-`122`）：同 provider/model 下 child 可复用**字节一致**的继承前缀；persona、tool-filter、generated-SDK 或路由变更会使继承历史**之前**的前缀失效，之后的历史 append-only。parent-delivery child 的结果回传指引（「Your final answer is delivered automatically if your parent is still online… If your last action is a message to your parent, the completion notice omits your final answer…」）经 `withResultDeliveryGuidance` 追加在**继承历史之后**的 initial user task 里，保持前缀字节稳定（`packages/subagent/subagent/src/continuation-messages.ts:83`-`96`）。

测试旁证：`subagent-fork-in-process.spec.ts:78`（seeds every completed parent turn through the last turn/end）、`:122`（forking mid-turn excludes the open turn）、`:168`（child 无自己的消息时不返回种子里的父输出）、`tool-subagent-control.spec.ts`（fork child 里 send_message 定义与排序字节一致）。

## 深度与谱系：嵌套边界

深度是双字段取大（`packages/subagent/subagent/src/depth.ts:28`-`36`）：`max(header.delegationDepth ?? 0, options.subagentDepth ?? 0)`——**持久 header 是单调 floor**，运行时值只能加深不能降（resume 后的 child 不能伪装 top-level）。child 深度 = parent + 1（`packages/subagent/subagent/src/child-agent.ts:50`-`55`）；超 `maxDepth` 抛 `SubagentDepthError`。seam 独占这两个字段（loop 不读不写）。

**上限有三层，默认值是关键驾驶座事实**：

| 层 | 来源 | 默认 |
|----|------|------|
| Host 设置 `maxDepth` | volatile 配置 | **1**——默认不允许多级嵌套（`packages/subagent/subagent/src/index.ts:189`） |
| 工具行 `maxDepth` | `number` 或 `'provider-managed'` | 省略 → Host 默认 1；`0` 禁止委派；`'provider-managed'` 不发 cap、递归预算归 child runtime（codex/claude-code 的 on-demand bundle 行即配 provider-managed，`packages/subagent/subagent-codex/cordis.patch.yml:9`；配置面 `packages/subagent/tool-subagent/src/index.ts:70`-`79`） |
| 请求级 `request.maxDepth` | 调用侧绝对上限 | 需 `depthLimit` 能力（`docs/subsystems/subagent.md:17`-`25`、`:113`） |

**没有显式的"禁止再委派"检查**——嵌套完全由深度预算控制：默认 maxDepth=1 时，depth-1 子代理再委派得 depth-2 > 1 的 `SubagentDepthError`（`packages/subagent/subagent/tests/continuation.spec.ts`）。

child 的 session header 由 `childSessionMeta` 写入（`packages/subagent/subagent/src/child-agent.ts:135`-`155`）：`cwd`（= 父 header cwd）、`agentPreset`（从父 **live scope chain** 读而非 header——防父切换后冷恢复 child 重建出错误工具集）、`parentSession`、`isSeeded`、`origin: 'subagent'`（仅导航分类，descriptor 才是 mode 权威）、`delegationDepth`。Workspace 继承经 cwd：同目录即同 Workspace（membership 要求 header 的 canonical cwd 等于 workspace 目录，`packages/workspace/workspace/src/types.ts:55`-`60`）；lineage trace 按 `parentSession` 递归向上（`packages/session-query/session-query/src/tracing.ts:132`-`150`）。

`SubagentRuntime.listDescendants` 递归读各级 catalog，稳定前序；不可读分支只停该支（`corrupt`/`unavailable`）；每行带 catalog parent 与 root-relative depth（`docs/subsystems/subagent.md:375`-`390`）。

## 权限与工具面：child 拿到什么

**工具面经 preset join 全量重建**：`applyChildComposition`（`packages/subagent/subagent/src/child-agent.ts:187`-`203`）在 child 创建窗口内做四件事——`agentPresets.composeFrom(childCtx, parent.ctx)` 加入父 preset（**没有这个 join，child 看到的是空工具注册表**）、注册固定 delegation-scope 声明、挂 per-child persona、`tools.restrict(toolFilter)`。**shipped 组合没有任何 toolFilter 配置**（bundle/preset 全部 yml 零命中）→ 子代理看到与父相同的模型可见工具集（subagent、subagent_fork、workflow、todo、goal 等全部在内）——能不能用另算（见 goal authority）。

**权限在第一个 await 之前捕获**（`packages/subagent/subagent/src/child-agent.ts:249`-`256`）：

- `permissionPreset` 仅继承 auto/danger-full-access 的身份；`sandboxMode` 只捕获父 session 的**显式**沙箱覆盖（不捕部署默认、不捕一次性授权）；`approvalPolicy` 钉死 `'never'`；以 `source: 'delegation'` 事件写入 child 日志、位于 fork seed **之后**（新 policy 覆盖旧 seed 状态）；冷恢复只重放已持久事件、不重捕获；
- 每个 Auto child 调用**独立审查**（`parentSession` + 创建 prompt + 认证消息；low/medium/high 见 `.agents/notes/implemented/feature/2026-08-28-auto-review.md`）；
- child 还被注入 `SUBAGENT_DELEGATION_CONTEXT` runtime-context（`packages/subagent/subagent/src/child-agent.ts:171`-`175`）：「your permission scope was fixed when you were started and cannot be widened from inside this session — operations that require approval are rejected automatically… state the limitation in your reply」。

## 一次委派一种形态：managed activation 与统一命名

`backgroundMode`（continuable / one-shot 二选一）已不存在：`dsh-tool-subagent` 的 Config 现在只有 `provider`/`toolName`/`modelSelection`/`modelDiscovery`/`agentOptions`/`agentPreset`/`allowedAgentPresets`/`maxDepth`（`packages/subagent/tool-subagent/src/index.ts:45`-`80`）。工具描述自述现行语义：

> This tool starts an independently managed subagent and immediately returns its name. If you are still online when it finishes, the runtime automatically delivers its completion notice. The notice includes the final answer unless the child sent you a message just before finishing.
>
> —— `packages/subagent/tool-subagent/src/index.ts:210`

紧随其后的是按 provider 能力二选一的分支（`:211`-`:213`）：provider 实现 `prepareContinuable` 时「Use `send_message` to steer it while running or continue its conversation after it finishes.」，否则「This backend does not accept follow-up messages.」。**continuable 因此是 provider 能力问题，不是每次调用的开关**：本地 spawn/fork 都实现 `prepareContinuable`，进程外后端只实现 `start`。

组合层事实：

| 组合 | subagent（spawn） | subagent_fork（fork） |
|------|-----------------|---------------------|
| base bundle | `provider: spawn`、`toolName: subagent`（`packages/bundle/base/cordis.patch.yml:391`-`395`） | `provider: fork`、`toolName: subagent_fork`（`:401`-`405`，保 KV 前缀注释 `:397`-`400`） |
| web preset | 同上 + `modelSelection: true`、`modelDiscovery: true`（`packages/bundle/web-app/presets/cordis.patch.yml:95`-`101`） | 同上、不加模型选择（`:102`-`106`） |
| codex / claude-code | **不在 preset**：由 on-demand bundle 提供（`ON_DEMAND_BUNDLES`，`packages/util/official-bundles/src/bundles.ts:76`-`79`，按需安装档位，与 `OPTIONAL_BUNDLES` 不同）。bundle 各插一行 `tool-subagent`：`provider: codex`/`claude-code`、`toolName: subagent_codex`/`subagent_claude_code`、`maxDepth: provider-managed`（`packages/subagent/subagent-codex/cordis.patch.yml:1`-`9`） | — |

**可写接口**（`packages/subagent/tool-subagent/src/index.ts:219`-`259`）：`{"name": "audit-refs", "description": "审计引用行号", "prompt": "打开下列文件核对每条 path:line……（自包含：fresh 不共享本对话上下文）"}`——`description` 是必填的 3-5 词显示标签，`name` 可选（小写字母开头，仅含小写字母/数字/连字符，最多 32 字符，同创建者下唯一；`lead` 保留给根会话；省略按 `agent-1`、`agent-2`… 自动编号），`cwd` 可选；`provider`/`model`/`reasoning_effort` 仅组合开启 `modelSelection` 时出现（`modelDiscovery: true` 则另注册共享 `list_subagent_models`，二者与 `subagent-model-selection-settings` 配合）；`agent_preset` 仅组合声明了可选 preset 时出现。**没有 `run_in_background` 参数**——返回物固定为 `{ kind: 'activation', name }`（`:261`-`:272`、`:334`）。

**本地 child（continuable）**：

- **返回时机**：`startActivation` 在 **inbox 接纳 initial prompt 即返回** `{childId, name, messageId?}`——`messageId` 只在后端有本地 inbox 时存在；不等 turn 开始，也不等消息进 Session log。
- **创建流程**（`packages/subagent/subagent/src/manager.ts:370`-`421`）：reserve childId 与同级唯一 name → 深度解析 → snapshot continuable descriptor（**版本 3**，`packages/subagent/subagent/src/descriptor.ts:48`）→ 首个 await 前 `captureDelegatedPolicyOverrides` → `holdOwnership` → `host.prepareContinuable`（provider 只贡献 seed）→ 锁内 `materialize` → `submitMaterialized`（parent delivery 时追加 `withResultDeliveryGuidance`）→ `establishCatalogChild` 写入 `subagent/catalog`（含 `name`）；任何失败回滚整个 child 并释放 name reservation。
- **持久性**：child 是 durable session（硬依赖 sessionPersistence，缺失即 `PERSISTENCE_UNAVAILABLE`，`:1335`-`1343`）；settled 只释放 Activation 与 handle，再 `send_message` 走冷恢复。
- **容量**：`maxActiveSubagents` 默认 **8**（volatile，`packages/subagent/subagent/src/index.ts:187`），ActivationPool 槽位在「不间断 continuable 链」间共享、root 间隔离（`packages/subagent/subagent/src/activation.ts:16`）。

**外部执行（one-shot 形态的后端）**：由 provider 的 `start` 承担，service 侧流程是 expectProvider → `assertCapabilities` → 深度/schema 校验 → `provider.start` → 仅当 `delivery === 'parent'` 时保留 name 并写入 external catalog 行（`packages/subagent/subagent/src/index.ts:267`-`292`、`:580`-`600`；`manager.ts:429`-`480`）；结算映射 `settleRunResult`（`packages/subagent/subagent/src/out-of-process.ts:151`-`178`）返回 `SubagentResult`（本地取消→`stopReason: 'aborted'`，执行异常→`stopReason: 'error'`，正常完成按 `normalizeSubagentDiagnostic(result)` 映射诊断与输出）。这类 backend 不接受后续消息，完成通知给出最终答案；显式后台化与收尾纪律由 `job_*` 工具面承担（见 [`05`](./05-background-jobs-and-wall-clock-schedules.md)）。

**settle notice**（结算通知）：settled 判定 = 无 pending inbox 且无 owned children（`packages/subagent/subagent/src/manager.ts:1034`-`1035`）；通知仅在 activation 曾被 announce 过、且 delivery 不是 caller 时发出（`:1119`-`1125`），向 durable direct parent 投递一行结算摘要（如 `Background subagent <name> finished and will do no further work unless you send it more.` + `Its closing message:` + 全部非空文本块；若 child 结束前最后一个动作刚好是给直接父发过 `send_message` 且之后无新 input/tool call，则改为 `It sent you a message just before finishing, so its closing message is omitted.`，没有收尾文本时改用 `It left no closing message.`。消息构造在 `packages/subagent/subagent/src/continuation-messages.ts:141`-`175`，`omitClosingText` 切换在 `manager.ts:578`-`580`、`:904`、`:912`；source `kind: 'subagent-settled'` / `form: 'notice'` 在 `continuation-messages.ts:29`-`39`——与 `:14`-`20` 的 `AgentMessageSource` 刻意区分，「a transcript that merged them would credit the child with words it never wrote」）；投递方式随父状态：idle → queue、运行中 → steer、父自身在 teardown → `parent.inject` 不唤醒（`manager.ts:1130`-`1134`）；**通知先于所有权释放**（`finishDisposal` 顺序：releaseSlot → notifySettlement → `subagent/end` → resolve result，`manager.ts:1102`-`1114`）。

Activation 所有权图（`packages/subagent/subagent/src/activation.ts:39`-`111`）：每个 Activation 拥有 `AgentHandle` 与 `ownedChildren: Set<SessionId>`；一个 Session 至多一个 live Activation；父在集合非空时不能结算；child 释放条件覆盖无活跃工作、Inbox 空、孙辈全处置、flush 结算与 `AgentHandle` 处置完成（`docs/subsystems/subagent.md:132`）。

## 控制面：send_message / list_agents / wait_agent / interrupt_agent

`@deepseek-ai/dsh-tool-subagent-control` 提供按名字寻址的**整棵 subagent 树**统一控制面（`packages/subagent/tool-subagent-control/src/index.ts`），`subagent:identity` 上下文告诉每个成员自己的树内名字（根为 `'lead'`，后代为从根算起的斜杠路径如 `reviewer/checker`，`names.ts:13`、`subagent/src/index.ts:305`-`314`）：

**`send_message` 是整棵 subagent 树内的按名双向通道**（`packages/subagent/tool-subagent-control/src/index.ts:43`-`84`）：

- **同树任意互发（不再限相邻一跳）**：参数 `agent` 接受 `lead`、全树名字或 Session id，经 `ctx.subagents.resolveName(sender, args.agent)` 解析（`subagent/src/index.ts:331`-`343`，斜杠路径查不到直接 `AGENT_NAME_NOT_FOUND`）；根与任意驻留 continuable 成员可**跨分支互发**（`manager.ts:567`-`583`、`docs/subsystems/subagent.md:198`）。目标运行中 → steer 最近 step；idle → 开新 turn；**absent（settled/冷）→ 仅冷恢复目标自身**：`resolveCreationAncestry` 逐跳验证创建祖先目录直至 live root（祖先本身无需全部驻留）→ 折叠目标非 seed 后缀的 descriptor → 经 `agents.resume()` 重建目标 → 提交等待中的 turn（`manager.ts:586`-`619`、`:1214`-`1262`，不经任何 provider）；
- **消息前缀与归属**：送达消息以 `Agent ${senderName} sent a message: ` 开头（`continuation-messages.ts:71`）+ `AgentMessageSource{kind: 'agent-message', form: 'relay', senderSessionId}`；当子代理给直接父发消息且随后未再调工具/领新输入时，父结算通知省略重复收尾文本（`manager.ts:578`-`580`）；
- 只确认送达（返回 `{messageId}`——inbox id 即回执），不回答案；发给 self、非同树成员、或 non-continuable child 一律拒绝。

**`list_agents` 列出整棵子树的可延续成员**（`packages/subagent/tool-subagent-control/src/list-agents.ts:15`-`97`）：用 `ctx.subagents.rootOf(parent)` 从根递归调用 `listDescendants(root.id)`，返回 `{ name, status, description? }[]`——包含 `lead` 与全部可达的 continuable 后代，one-shot 仍是遍历通路但过滤不列出（`:33`「One-shot children cannot be continued by send_message」）；路径格式为 `reviewer/checker`，不可读分支在同位置标出 `corrupt`/`unsupported`/`unavailable` 诊断；底层不加载/resume 任何 Agent；`list_agents` 强依赖 `session-projection` 挂载（`packages/bundle/base/cordis.patch.yml:163`-`174`）。

**`wait_agent` 等待下一次 inbox 输入**（`packages/subagent/tool-subagent-control/src/wait-agent.ts:26`-`118`）：只等待发给当前精确活体 caller `inbox.nextStep` 的新输入（包括 agent 消息、结算通知、人类 steer），返回 `{ timedOut: boolean }`（`timeout_ms` 10000–3600000，默认 30000）；同一模型工具调用（`rootCallId`）内先前已报告过的待处理消息不会重复触发唤醒。

**`interrupt_agent` 不等待停止（在 shipped `base` / `web-app` 默认关闭）**（`packages/subagent/tool-subagent-control/src/index.ts:24`-`32`、`:118`-`157`；`packages/subagent/subagent/src/manager.ts:194`-`240`）：插件配置 `interrupt` 默认 `true`，但 shipped `base` 与 `web-app` preset 均设 `interrupt: false`（保留服务层 API）。开启时先按精确活体 caller、禁 self、activation `ancestry` WeakSet 同步授权（user authority 走 Host/Remote 会话权限），对 local child 走 `agent.cancel(cause, { keepInbox: true })` 即返回（Activation、未认领 inbox 与后代不受影响）；对 external child 走 `controller.abort()` 并处置整台 Activation。

## 与相邻原语的关系

- **workflow 的 `agent()` 钩子就是 subagent 调用**：每次 `agent()` 经 `ctx.subagents.startActivation({ provider, delivery: 'caller', ... })` 发布 child（[`01`](./01-scripted-workflow-and-sandboxed-fan-out.md) 归属节）；`caller` 投递不进入命名空间也不发 parent 结算通知。
- **agent-teams 直接使用标准 subagent 工具与统一控制面**：开启会话级 `team/mode` 后，teammate 由标准 `subagent` / `subagent_fork` 按 `name` 启动，成员发现与跨分支消息走 `list_agents` / `send_message` / `wait_agent`，`tool-agent-team` 仅叠加 4 个 `team_task_*` 工具（[`06`](./06-persistent-teams-with-a-shared-task-board.md) 与 [`../../experimental/02-agent-teams.md`](../../experimental/02-agent-teams.md)）。
- **goal 工具对子代理可见但操作被 authority 层拒绝**：`hasDirectHumanInput` 显式检查精确活体归属并排除 `header.origin === 'subagent'` 的子会话（`packages/goal/tool-goal/src/authority.ts:79`-`83`，拒绝文案「this goal operation requires a direct human turn on a top-level agent」，`:101`）；`complete`/`blocked` 另接受 exact goal-round authority（`:110`-`116`），但 **fork/resume 后 goal 一律 disarmed**（`packages/goal/tool-goal/src/index.ts:117`；`goal.spec.ts:227`-`233`：fork child 继承 goal 但 `activation: 'disarmed'`）——子代理继承的 goal 永远不会自己跑轮。三道门合起来：子代理实际无法有效操作 goal。

## 常见误解

| 你以为 | 实际上 |
|---|---|
| fork 会持续同步父的新消息 | 种子在创建时固化；父后续轮次不进 child，新消息只能经 `send_message` |
| 子代理继承父的权限、可以在内部提权 | 权限在第一个 `await` 前捕获；运行时上下文明确它「cannot be widened from inside this session」 |
| 深度是「这一层还能再分几层」 | 深度是绝对量，持久 header 是单调 floor；`maxDepth` 是绝对上限，不做预算分配 |
| `interrupt_agent` 会等目标停下来 | 同步返回。local child 只取消当前 turn（keepInbox，Activation 保留）；external child 的 Activation 被整台处置、不可续 |
| one-shot / continuable 是每次调用的参数 | 由 provider 是否实现 `prepareContinuable` 决定，不是调用方开关 |

## 源码入口

| 路径 | 一句话 |
|------|--------|
| `docs/subsystems/subagent.md` | seam 权威文档：能力旗标、start request、seed、深度、权限、interrupt、settle notice |
| `packages/subagent/subagent/src/types.ts` | `SubagentStartRequest`/`SubagentCapabilities`/provider 接口（`:123`-`198`、`:316`-`340`） |
| `packages/subagent/subagent/src/index.ts` | 服务注册、`startActivation`（`:267`-`292`）、capability 校验（`:580`-`600`）、`maxDepth` 默认 1（`:189`）、`maxActiveSubagents` 默认 8（`:187`） |
| `packages/subagent/subagent/src/manager.ts` | continuation manager 与 Activation 注册表：物化、sendMessage 跨树按名路由、冷恢复不走创建祖先、容量池、interrupt、settled 判定与 settle notice |
| `packages/subagent/subagent/src/activation.ts` | Activation 类型与 ActivationPool |
| `packages/subagent/subagent/src/child-agent.ts` | childSessionMeta、applyChildComposition（preset join）、delegated policy 捕获 |
| `packages/subagent/subagent/src/depth.ts` | 双字段深度取大、单调 floor |
| `packages/subagent/subagent/src/descriptor.ts` | 版本 3 descriptor：冷恢复身份，不快照 merge-extensible 字段 |
| `packages/subagent/subagent-fork-in-process/src/index.ts` | fork 种子：`findLast(turn/end)` 切片、一次性快照 |
| `packages/subagent/tool-subagent/src/index.ts` | 工具层：双 provider wording、`name` 命名、`modelSelection`/`modelDiscovery`、activation 返回物与参数面（`:116`-`140`、`:207`-`272`） |
| `packages/subagent/tool-subagent-control/src/index.ts` | `send_message` / `subagent:identity` / 可配置 `interrupt_agent`（shipped `interrupt: false`） |
| `packages/subagent/tool-subagent-control/src/list-agents.ts` | `list_agents`：全树 continuable 发现与 `name` 路径 |
| `packages/subagent/tool-subagent-control/src/wait-agent.ts` | `wait_agent`：等待下一次 inbox 输入 |
| `packages/goal/tool-goal/src/authority.ts` | goal 权限：检查精确活体归属并排除 `origin: 'subagent'` |
| `packages/bundle/base/cordis.patch.yml:386`-`405` | base 组合：`tool-subagent-control`（`interrupt: false`）与 `subagent`/`subagent_fork` 两行 |
| `packages/bundle/web-app/presets/cordis.patch.yml:91`-`106` | web preset：`tool-subagent-control` 与 `subagent` 开 `modelSelection`/`modelDiscovery`、fork 保持固定路由 |
