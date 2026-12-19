# Agent 运行时身份：显式属主与 initiator 权限判据

> **为什么单独有这一页**：写插件或改遥测/权限逻辑时，人很自然会想从手里拿到的 `ctx` 上顺手取一个 `ctx.agent`——但 DSH 刻意拒绝在 `Context` 上挂任何反向属性，否则服务注册域与单次会话身份一旦搅在一起，Host 转发、子代理归属和权限校验都会被迫靠猜。本页解释**为什么没有 `ctx.agent`、运行时身份如何通过显式参数与 `withInitiator` 因果边界传递**；读懂这一页，才不会在扩展点里写错属主或绕破权限门。

## 一句话

Context 上**没有**反向的 `ctx.agent` 属性；身份只在拥有它的地方显式传递——`AgentSetup(agentCtx, agent)`、显式传参的服务调用、以及 loop 用 `withInitiator` 划出的因果边界。这条边界是**权限判据**：goal round driver 靠它区分 host 的 Pause 与模型自己的 `update_goal pause`。

## 源码核验入口

| 路径 | 角色 |
|------|------|
| `packages/core/agent/src/index.ts` | `AgentSetup`、`AgentRegistry.register()`/`enter()`、initiator 边界 API |
| `packages/core/agent-loop/src/index.ts` | factory：`loopCtx.agents.enter(agent)` 注册 Agent |
| `packages/core/agent-loop/src/agent.ts` | `wakeDriver()` 用 `withInitiator` 包住整段 activity |
| `packages/goal/goal-round-driver/src/index.ts` | host pause / model pause 的分支判据 |
| `packages/subagent/tool-subagent/src/index.ts` | 执行时从显式 `exec.agent` 取父代理并按需读 Host `subagentModelSelection` 策略 |
| `packages/core/agent/src/runtime-types.ts` | scoped event（如 `agent/created`、`agent/status`）的 payload 自带 `agent` |

## 为什么没有 `ctx.agent`

Context 与 Agent 回答两个不同的问题：Context 是注册与生命周期所有者，Agent 是这次操作的身份（选哪个 Session、谁是运行时属主、事件主体是谁、权限归谁、wire 身份是谁）。反向属性（任何拿到 Context 的代码都能反查 Agent）会把两者混为一谈，并逼出补偿机制——Host Remote 转发从路由 subject 反查、创建路径从调用方 Context 推断父属、适配器维护反向身份扫描。

因此身份只按显式解析：Typert 的 lookup 与 host context provider 都以 wire 字段 `agentId` 为输入，`resolve: sessionId => this.get(sessionId)`（`packages/core/agent/src/index.ts`；session-controller 有异步版本）。`agent.ctx` 仍是注册与生命周期所有者，但不暴露任何反向 Agent 属性。决策记录：[`2026-08-31-explicit-agent-runtime-identity`](../../.agents/notes/archived/architecture/2026-08-31-explicit-agent-runtime-identity.md)（显式身份传递）与 [`2026-07-15-agent-initiator-scope`](../../.agents/notes/implemented/architecture/2026-07-15-agent-initiator-scope.md)（注册作用域与 initiator 私有链，独立成立）。

## 身份显式传递

- `AgentSetup` 的签名是 `(agentCtx: Context, agent: Agent)`（`packages/core/agent/src/index.ts`）：setup 回调同时拿到「注册落在哪个 Context」与「这次操作属于哪个 Agent」，无需从前者推后者。父创建子时，setup 回调的 Agent 参数是**子**，因果父由 initiator 边界或子代理运行时目录显式关联。
- `AgentRegistry` 本身保持扁平的实时注册表：`AgentRegistry.register()` 与 loop 侧 `create`/`resume`/`createFromData` 都统一通过单参 `enter(agent)`（`packages/core/agent/src/index.ts` 的 `AgentRegistry.{register,enter}`、`packages/core/agent-loop/src/index.ts` 的 `initializeAgent()`）把 Agent 放进注册表，不在 `CreateAgentOptions`、`ResumeAgentOptions` 或 `AgentRegistry` 上携带 `parentAgent`、`roots()` 或 `isOwnedBy()`。
- **subagent 归属不靠 live registry 继承**：`SubagentActivationManager` 通过 `this.ownerCtx.agents.resume`/`create` 创建或恢复成员时不需要传递 `parentAgent`（`packages/subagent/subagent/src/manager.ts`），子代理树系与激活关系由 `SubagentRuntime`（`subagent/catalog` 与 activation tree）显式持有，而非从 `Context` 或 `AgentRegistry` 反推。

### 对 subagent 的直接后果

同一条原则决定了 subagent 的 model-selection 继承与消息投递都不依赖隐藏的 Context 反查：`tool-subagent` 的装载签名是 `apply(ctx, config)`（`packages/subagent/tool-subagent/src/index.ts`），工具 `execute(args, exec)` 显式从 `exec.agent` 取得 `parent`（缺席即抛 `ToolContextUnavailableError`），通过 `parentAgentOptionsForDelegation(parent)` 读取父代路由，并按需向可选 Host 服务 `ctx.get('subagentModelSelection')` 读取默认路由与允许路由表（`defaultRoute()` / `allowedRoutes()`）；host 侧对成员的消息投递走 `SubagentRuntime` 上的 `@Remote('prompt')`（`packages/subagent/subagent/src/index.ts`），转调 `manager.deliverPrompt(...)`（`packages/subagent/subagent/src/manager.ts`）。机制细节见 [`subagent/02-subagent-catalog.md`](../capability-seams/subagent/02-subagent-catalog.md)。

## initiator 边界

![initiator 边界：谁在边界内、谁在边界外](./figures/initiator-boundary.svg)

`withInitiator(agent, operation)` 把一段进程内操作标记为「继承自这个 Agent」，`currentInitiator()` 读当前边界，`withoutInitiator(operation)` 显式清除归属（`packages/core/agent/src/index.ts` 的 `AgentRegistry.{withInitiator,currentInitiator,withoutInitiator}`）。契约写明 presence 既不是存活证明也不是授权——它只回答因果归属。

loop 在 `wakeDriver()` 里用 `this.loopCtx.agents.withInitiator(this, () => this.kick())` 启动 driver（`packages/core/agent-loop/src/agent.ts` 的 `ReactLoopAgent.wakeDriver()`）：整个 activity（若干 turn、step、工具执行）都落在「以该 agent 为 initiator」的边界内。反过来，goal round driver 的调度任务在 `requestDrive()` 中用 `ctx.agents.withoutInitiator(async () => { … })` 包住（`packages/goal/goal-round-driver/src/index.ts`），因为后台调度不属于任何 agent 的 turn。

## initiator 作为 pause 来源判据

`goal/changed` 监听器解构 `change`，并用 initiator 判定 pause 的来源（`packages/goal/goal-round-driver/src/index.ts` 的 `goal/changed` 监听器）：

```ts
if (change.operation === 'pause' && agent.status === 'running'
  && ctx.agents.currentInitiator() !== agent) {
  agent.cancel({ kind: 'user' }, { keepInbox: true })
}
```

- **host 发起**的 pause（Web 按钮等 agent initiator 边界之外的路径）满足 `currentInitiator() !== agent`，于是正在跑的 turn 被 `agent.cancel` 直接中止——Pause 成为真正的「现在停下」，而不只是「别再开新一轮」。`keepInbox` 保留待处理输入。
- **模型自己**的 `update_goal pause` 在自身 turn 内运行，`currentInitiator() === agent`，于是正常跑完当前 turn，pause 从下一轮起生效。

同一个 initiator API 服务两类判据：`goalToolExecution` 用 `currentInitiator() !== agent` 拒绝「不在自己 active driver 内」的 goal tool 调用（`packages/goal/tool-goal/src/authority.ts`）；driver 的 pause 分支则用它区分**两个都合法的发起者**（host 与 model），据此决定是否中止正在跑的 turn。goal 工具授权（`requireDirectHuman` / `completionAuthority`）基于 live agent 与 initiator，是另一层判据。被中止的 turn 与随后的 resume 时序（revision 栅栏）见 [`02-goal-round-driver.md`](./02-goal-round-driver.md) 的「host pause 与 revision 栅栏」。

## 与四层边界的关系

activity 层兼具「运行连续性」与「initiator 归属」两重语义。除了回到 idle 且 inbox 无待唤醒消息外，host pause 会经 `goal/changed` 主动触发 `agent.cancel` 收敛正在运行的 turn；step / turn / goal 三层的结束条件保持不变。四层划分与「idle 不等于完成」的完整说明见 [`03-activity-vs-goal-boundaries.md`](./03-activity-vs-goal-boundaries.md) 与 [`00-map.md`](./00-map.md)。
