> **页名与毕业注记**：文件名仍保留历史落点 `experimental/02-agent-teams.md` 以维持既有跨域直达链接；**Agent Teams 已从 `packages/experimental/` 毕业**，现拆入 `packages/team/{agent-team,tool-agent-team}/` 与 `packages/client/ui-agent-team/`，`@deepseek-ai/dsh-experimental-agent-team-profile` 已进入 `RETIRED_BUNDLES`，能力随 `dsh-base` / `dsh-web-app` 出货并由每根会话的 `team/mode` 开关按需激活。

# Agent Teams：多代理共享任务板

> 你熟悉 subagent：派一个 worker 出去，拿回结果，还能用 `send_message` 续聊。但长协作还缺两样东西：**一块团队共享的任务板**（依赖 DAG、claim/complete、乐观锁 CAS），以及**开关清晰的会话协作模式**。Agent Teams 在 `0.2.2` 系列毕业后不再造第二套成员创建与消息系统，而是专注做**根会话共享的任务板服务（`ctx.agentTeams`）**：成员创建、命名寻址、对等互发、等待唤醒与中断**全部直接复用标准具名 subagent 控制面**，不再存在旧的 `spawn_teammate` 或独立 `agent-team-profile` 互斥包。

## 从一次委派到共享任务协作

![Agent Teams 的构造：共享任务板与具名 subagent 协同](./figures/team-anatomy.svg)

先对比两条线怎么配合：

| | 具名 subagent（由 `subagent` seam 与控制工具提供） | Agent Teams 叠加层（由 `packages/team/*` 提供） |
|---|---|---|
| 身份与名册 | 兄弟唯一短名（如 `reviewer`，路径如 `reviewer/checker`，根恒为 `lead`）；记入父会话 `subagent/catalog`（v3） | 不再单独维护名册；所有树成员直接作为协作团队参与者 |
| 通信与等待 | `send_message({ agent, message })` 直投目标 inbox；`wait_agent` 等下一条 inbox 输入；`list_agents` 列出整棵树 | 不再另设 mailbox；任务状态变化**不唤醒 `wait_agent`**，需显式 `send_message` |
| 共享状态 | 无任务板 | 共享任务板（`team/task`、`team_task_*` 四工具、DAG 依赖、CAS revision、advisory `writeScopes`） |
| 启停边界 | 随 `dsh-base` / preset 挂载 | 随 `dsh-base` / `dsh-web-app` 挂载，但新根会话默认 `enabled: false`，通过根会话 `team/mode` 切换 |

三个概念要点：

- **Lead 是隐式的**：每个普通 runtime 根都是一个 Team 的 Lead，`TeamId` 就是其 `SessionId` 的 branded 别名（`packages/team/agent-team/src/types.ts:8`-`17`）；根的名字恒为 `ROOT_AGENT_NAME = 'lead'`（`packages/subagent/subagent/src/names.ts:13`）。
- **teammate 就是具名 subagent**：成员创建与上下文继承直接走标准 `subagent`（fresh）与 `subagent_fork`（继承已完成轮），`tool-agent-team` 在构造与初始化期也会显式拒绝旧键 `interrupt` / `freshProvider` / `forkProvider`（`packages/team/tool-agent-team/src/index.ts:24,95`-`99`）。
- **服务是带 `@Remote` 的宿主服务**：`TeamService extends TypertRemoteService`（`packages/team/agent-team/src/index.ts:46,61`，`super(ctx, 'agentTeams')`），inject `['agents', 'sessions', 'sessionPersistence', 'sessionProjections', 'subagents']`（`:47`），仅通过 `@Remote setEnabled` 对外暴露根会话模式切换，同时仍拒绝历史 config 键 `maxMembers` / `maxMessageBytes` / `disposalTimeoutMs`（`:35,62`-`69`）。

## 跑起来是什么样

启用团队协作的典型操作序列只有两步启动、四步推进：

1. **开启模式**：用户在 Web 模型选单打开 **Enable agent teamwork**（经 `remote.agentTeams.setEnabled` 写入根会话 `team/mode`，或由宿主配置 `defaultEnabled: true` 对新根会话在 `agent/created` 时开启，`packages/team/agent-team/src/index.ts:79`-`86`）。
2. **建人建任务**：Lead 正常调 `subagent({ name: 'builder', ... })` 与 `subagent({ name: 'reviewer', ... })`（或 `subagent_fork`）创建具名子节点，再调 `team_task_create` 创建「实现 X」与「审查 X」（带 `blocked_by` 与 advisory `write_scopes`）。
3. **派工与认领**：Lead 调 `send_message({ agent: 'builder', message })` 发出工作指示（`agent-team` 明确规定「Task readiness never starts an owner」，`packages/team/tool-agent-team/src/index.ts:31`）；成员用 `team_task_list` 查看就绪任务并用 `team_task_update({ action: 'claim', expected_revision })` 认领与 `complete`。
4. **等待与收尾**：Lead 用 `wait_agent` 等团队成员发来的消息或完成通知，醒后先 `list_agents` 与 `team_task_list` 复核最新状态（不轮询）。

**边界**：`team/mode` 只在根会话写入，整棵运行时子树共享同一选择（`isEnabled` 通过 `ctx.subagents.rootOf(caller)` 查根投影，`packages/team/agent-team/src/index.ts:94`-`97`）；任务变更是**纯状态写**，**不结束 `wait_agent`、不写 inbox、不唤醒 idle 成员**（`packages/team/tool-agent-team/src/index.ts:33`）；普通 `subagent_fork` 产生的新会话根用 `inheritedEventCount` 屏蔽父日志继承的 `team/mode`（`packages/team/agent-team/src/projection.ts:109`-`110`），不会误继承前一个树的开启状态。驾驶座视角的完整工作流与协作纪律见 [`../delegation-and-orchestration/delegation-primitives/06-persistent-teams-with-a-shared-task-board.md`](../delegation-and-orchestration/delegation-primitives/06-persistent-teams-with-a-shared-task-board.md)。

## 状态住在 Lead 的日志里

这是全页最重要的架构事实：**durable log, derived state**。Team 不另设存储——

- 任务更新往 Lead Session 追加 `team/task`（v2）事件，**先 append 后 flush 成功才算操作成功**（`TeamJournal.appendAndFlush`，`packages/team/agent-team/src/journal.ts:62`-`74`；flush 失败或无持久化监听者时抛 `TEAM_TASK_PERSISTENCE_UNCONFIRMED`，提示调用方先读再重试）；模式切换写 `team/mode`（`packages/team/agent-team/src/index.ts:116`-`117`）。历史上的 `team/member` 与 `team/message/queued` / `team/message/delivered` 仍保留在 `SessionEventMap` 类型声明中作兼容（`packages/team/agent-team/src/types.ts:178`-`190`），但现行 `projection.ts` 仅折叠 `team/mode` 与 `team/task`（`packages/team/agent-team/src/projection.ts:107`-`124`），成员发现完全交给 `subagent/catalog` 投影。
- 全部 `team/*` 事件均不进对话上下文面（log-only），派生模型历史不受协调记录污染。
- 浏览器端在主头面板通过 `useProjection('agentTeam')` 订阅 `agentTeam` 投影（状态版本 `stateVersion: 7`，`packages/team/agent-team/src/projection.ts:210`-`217`）；除模型选单切换开关时调用 `remote.agentTeams.setEnabled` 之外，**UI 面板本身不做任务读写 RPC**（`packages/client/ui-agent-team/src/client/mount.ts:39`-`70`）。

## 任务板与协作边界

**任务板状态机与授权**（`TeamTaskBoard`，`packages/team/agent-team/src/task-board.ts`）：

- 任何启用 Team 模式的树成员可调 `createTask`（上限 `maxTasks`，默认 `256`、`packages/team/agent-team/src/index.ts:32`）、`getTask`、`listTasks`；删除任务写入 `status: 'deleted'` tombstone，不占活跃配额（`:59`）。
- 依赖 DAG（`blockedBy`）由 `assertTaskGraphCandidate` 校验（`packages/team/agent-team/src/task-graph.ts:26`-`69`）：拒绝缺失、重复、自环、成环。仅当 `status === 'pending'` 且所有 `blockedBy` 都已 `'completed'` 时 `ready: true`（`packages/team/agent-team/src/task-view.ts:22`-`24,53`）。
- 八种 CAS 动作（`claim` / `release` / `edit` / `set_dependencies` / `complete` / `reopen` / `reassign` / `delete`）：全部校验 `expectedRevision === current.revision`，过时副本抛 `TEAM_TASK_STALE_REVISION`（`task-board.ts:128`-`133`）；`reassign` 仅 Lead 可用，且要求目标是 `root` 或仍 continuable 的后代（`:188`-`203,232`-`238`），工具层通过 `ctx.subagents.resolveName` 把模型传入的名字（如 `lead`、`reviewer`）解析为 `SessionId`，同时保存 `ownerName` 供展示与工具投影回 `owner`（`tool-agent-team/src/index.ts:80,100`-`101,230`）。
- 文件写范围提示（`writeScopes`）：规范化工作区相对路径前缀，与其它 `in_progress` 任务路径前缀包含重叠时只产生 `writeScopeWarnings`，**只警告、不加锁、不阻塞**（`task-view.ts:35`-`42`）。

**消息、等待与中断（复用的 subagent 原语）**：发送直接调用 `send_message`（写入目标 inbox、steerable 或冷恢复 idle 目标），等待使用 `wait_agent`（无 `noProgress` 字段，仅报告 `{ timedOut }`），中断使用 `interrupt_agent`（`dsh-base` 与 Web 内置预设默认通过 `tool-subagent-control` 设置 `config.interrupt: false`，即默认不暴露 `interrupt_agent` 给模型，需在 profile 显式开启）。

## 模型看见什么：四个任务工具与条件挂载

![启用 Agent Teams：随默认组合出货，按根会话 team/mode 条件显隐](./figures/team-composition-scope.svg)

`tool-agent-team` 不再做工具集禁用或同名遮蔽（`packages/team/tool-agent-team/src/index.ts:112`-`234`），它只注册 **4 个团队任务工具**与 **1 段条件系统提示**：

- **`team_task_create` / `team_task_list` / `team_task_get` / `team_task_update`**：0.3.0 起由 `AgentToolRegistry` 的 `tools.set(agent, enabled(agent) ? TEAM_TOOL_NAMES : [])` 按 Agent 设集（`packages/team/tool-agent-team/src/index.ts:120`；旧 `{ when }` 步骤条件已由 provider 按 Agent 加工具取代）——未开 `team/mode` 的会话（或独立冷恢复导致无可用根的子会话，`UNAUTHORIZED` 时返回 `false`，`:102`-`110`）根本看不见这 4 个工具。
- **`team:policy`（`SYSTEM_PROMPT` 节）**：同样按 `enabled(agent)` 返回策略文本或空串，明确告知共享工作目录、先 `list`/`get`/`claim`/`complete`、写范围仅为建议，以及**任务变更不唤醒等待、需要人接手必须发 `send_message`**。
- **不再存在独立互斥 bundle**：`dsh-base` 默认已挂载 `agent-team` 与 `tool-agent-team`（`packages/bundle/base/cordis.patch.yml:366`-`372`）；`dsh-web-app` 默认已挂载 `ui-agent-team`（`packages/bundle/web-app/cordis.patch.yml`），并在标准预设/base 中保留 `tool-subagent`、`tool-subagent-fork`、`tool-subagent-control`；旧 `@deepseek-ai/dsh-experimental-agent-team-profile` 已进入 `RETIRED_BUNDLES`，宿主加载旧 profile 时自动剥离（`packages/util/official-bundles/src/bundles.ts:37`-`42`）。

## 上限与合同边界

| 位置 | 字段 / 限制 | 含义 |
|---|---|---|
| `packages/team/agent-team/src/index.ts:32,49`-`52` | `maxTasks`（默认 `256`） | 单个 Team 允许保留的最大未删除任务数 |
|同上 | `defaultEnabled`（默认 `false`） | 是否在非子会话 root `agent/created`（`startup`）且未记录过 `team/mode` 时自动写入开启 |
| 已移除字段 | `maxMembers` / `maxMessageBytes` / `disposalTimeoutMs` | 显式拒绝；由 `ctx.subagents` 的 `maxActiveSubagents` 与 inbox 机制统管 |

已知不支持：独立工作目录隔离、跨进程分布式任务板、以及成员断开后自动释放已认领任务的所有权（详见 `packages/team/agent-team/README.md`）。

## 源码入口

| 包 / 文档 | 一句话 |
|---|---|
| `packages/team/agent-team/` | `ctx.agentTeams` 宿主服务（`@Remote setEnabled`、`TeamJournal`、`TeamTaskBoard`、`teamProjectionDefinition` v7） |
| `packages/team/tool-agent-team/` | 四个条件注册的 `team_task_*` 工具 + `team:policy` 条件提示节 |
| `packages/client/ui-agent-team/` | Web 模型选单开关、停用确认框与头部 `Subagents` 下方折叠 Task Board |
| `packages/subagent/tool-subagent-control/` | 被直接复用的具名 `send_message` / `list_agents` / `wait_agent` / `interrupt_agent` |
| [`agent-team README`](../../packages/team/agent-team/README.md) | 任务操作、模式切换与限制的权威说明 |
| [`docs/subsystems/agent-team.md`](../../docs/subsystems/agent-team.md) | 持久类型与 `ctx.agentTeams` 接口文档 |

session event log 与 projection 底层机制见 [`../session-and-loop/00-map.md`](../session-and-loop/00-map.md)；具名 subagent 命名与控制语义见 [`../delegation-and-orchestration/delegation-primitives/02-bounded-delegation-with-fresh-and-forked-subagents.md`](../delegation-and-orchestration/delegation-primitives/02-bounded-delegation-with-fresh-and-forked-subagents.md)；驾驶座工作流见 [`../delegation-and-orchestration/delegation-primitives/06-persistent-teams-with-a-shared-task-board.md`](../delegation-and-orchestration/delegation-primitives/06-persistent-teams-with-a-shared-task-board.md)。
