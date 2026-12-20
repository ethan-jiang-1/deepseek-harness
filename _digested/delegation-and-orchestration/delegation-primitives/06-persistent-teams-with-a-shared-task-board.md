# Persistent Teams with a Shared Task Board · 持久团队与共享任务板

> 本页回答：Agent Teams 并入标准 subagent 树后，会话级的 `team/mode` 如何激活四个共享任务工具？Lead 与具名成员的实际工作流怎么组织？`team:policy` 里的协作纪律有哪些？服务、`team/mode`、`team/task` 投影与 UI 落点见 [`../experimental/02-agent-teams.md`](../../experimental/02-agent-teams.md)；能力继承与寻址见 [`composition/01`](../preset-composition-and-contract-placement/01-channel-capability-differences-and-inheritance.md)；底层 subagent 创建与树内控制面见 [`02`](./02-bounded-delegation-with-fresh-and-forked-subagents.md)。

> 源码核验入口：`packages/team/tool-agent-team/src/index.ts`（`TEAM_POLICY` 与四个条件任务工具）、`packages/team/agent-team/src/{index,task-board,task-graph,task-view,projection,journal}.ts`、`packages/subagent/tool-subagent/src/index.ts`、`packages/subagent/tool-subagent-control/src/{index,list-agents,wait-agent}.ts`、`packages/bundle/base/cordis.patch.yml`（`id: agent-team` / `id: tool-agent-team`）。

## 读完你能回答

- 开启 Team mode 后，模型可见面实际多了什么、为什么不再禁用 `subagent`？
- Lead 与队友怎么把标准 subagent 工具、控制工具与四个任务板工具串成工作流？
- 为什么任务 `ready` 不等于已派发、`team_task_*` 变更不会唤醒 `wait_agent`、`completed` 不等于完成？

## 心智模型

一句话：**Team 不是替换委派工具的特殊模式，而是在标准 subagent 树上按会话开关的条件共享任务板。**

- 每个普通 runtime 根都是隐式 Lead（`TeamId` 即其 `SessionId`），无需单独「创建团队」步骤。
- Team 能力包已并入 `base`（`team/mode` 默认关闭），启用后仅条件激活 4 个 `team_task_*` 工具与 `team:policy`；成员创建、发现、跨分支互发与等待全走统一的 `subagent` / `subagent_fork` / `list_agents` / `send_message` / `wait_agent`。
- 任务板是协调数据（CAS + 写时全图校验 + 读时推导就绪），**就绪不派工，任务变更也不结束 `wait_agent`**——派工与推进靠 `send_message`。

## 为什么是这个形状：设计考量

**为什么是标准 subagent 树上的条件层**：subagent 树自身已经提供根名 `lead`、同级唯一命名 `name`、斜杠路径名（如 `reviewer/checker`）、跨分支按名 `send_message`、全树 `list_agents` 与 inbox `wait_agent`。Team 因此收缩成单一领域责任：**会话级 `team/mode` 开关 + 持久共享任务板**（历史演进见 [`../../_change_log/`](../../_change_log/00-index.md) 与 `.agents/notes/archived/architecture/2026-10-15-agent-teams-as-subagents.md`，已归档；历史独立包 `@deepseek-ai/dsh-experimental-agent-team-profile` 已列入 `RETIRED_BUNDLES`）。`packages/team/` 下的 `agent-team` 与 `tool-agent-team` 随 `base` 默认挂载（`web-app` 挂载 `ui-agent-team`），默认对普通会话零干扰；用户或部署打开 `team/mode` 时，当前 Lead 与所有可达 continuable 后代共享同一块任务板。

## 启用方式：base 常驻 + 会话级 `team/mode`

当前挂载事实（`packages/bundle/base/cordis.patch.yml` 的 `id: agent-team` / `id: tool-agent-team`；`packages/bundle/web-app/cordis.patch.yml` 的 `id: ui-agent-team`）：

| 层 | 行为 | 来源 |
|---|---|---|
| `base` bundle | 挂载 `@deepseek-ai/dsh-agent-team`（`maxTasks: 256`、`defaultEnabled: false`）与 `@deepseek-ai/dsh-tool-agent-team`；`tool-subagent` / `tool-subagent-fork` / `tool-subagent-control` 原样保留 | `packages/bundle/base/cordis.patch.yml`（`id: agent-team`、`id: tool-agent-team`、`id: tool-subagent*`） |
| `web-app` bundle | 挂载 `@deepseek-ai/dsh-client-ui-agent-team`；会话菜单提供 **Use Agent Teams** 开关，调用 `TeamService.@Remote setEnabled` 写入 `team/mode` | `packages/team/agent-team/README.md:28`、`packages/team/agent-team/src/index.ts`（`setEnabled`） |
| 历史包与旧键退役 | `@deepseek-ai/dsh-experimental-agent-team-profile` 列入 `RETIRED_BUNDLES`；`maxMembers`、`maxMessageBytes`、`disposalTimeoutMs`、`interrupt`、`freshProvider`、`forkProvider` 等旧配置键均在 `REMOVED_CONFIG_KEYS` 中加载即报错 | `packages/util/official-bundles/src/bundles.ts`（`RETIRED_BUNDLES`）、`agent-team/src/index.ts:35`、`tool-agent-team/src/index.ts:25` |

**条件激活**：`tool-agent-team` 通过 `AgentToolRegistry` 跟踪每个 Agent 的根会话 `ctx.agentTeams.isEnabled(agent)` 状态（在 `agent/created`、`subagent/start`、`team/mode` 事件与 `agent/disposed` 时同步），`team:policy` 则在 prompt 组装时动态求值（`packages/team/tool-agent-team/src/index.ts`、`packages/team/tool-agent-team/README.md`）；当根会话未启用 Team（或某冷恢复后代已找不到活体 root）时，4 个 `team_task_*` 工具与 `team:policy` 从模型视野完全消失，而标准 `subagent` / `send_message` / `list_agents` / `wait_agent` 不受影响。

**领域上限**（`packages/team/agent-team/src/index.ts:32`, `:49`-`52`）：`maxTasks` 默认 `256`（非删除任务数上限）、`defaultEnabled` 默认 `false`。成员并发与容量回落至 subagent runtime（如默认 `maxActiveSubagents = 8`）与深度限制。

## Lead 的工作流：任务板与标准 subagent 树怎么串

```text
用户开启 Use Agent Teams（写 team/mode { enabled: true }；默认关闭）
  → subagent / subagent_fork({ name, description, prompt })（带 name 参数；省略则 agent-1…）
  → team_task_create（subject + description + blocked_by + write_scopes）
  → send_message({ agent: "<name>", message }) 派活（steer / queue / 冷恢复）
  → wait_agent（等新 inbox 输入：relay / settle notice / 用户 steer；任务变更不会唤醒）
  → list_agents（重读全树 name/status，不轮询） + team_task_list / team_task_get
  → 队友 claim（CAS revision）→ 执行 → complete；或 Lead 用 reassign 指派
  → Lead 等齐必需 teammates → 最终答案
```

驾驶座要点（`TEAM_POLICY` 与 4 个 `team_task_*` 工具注册，见 `packages/team/tool-agent-team/src/index.ts`）：

- **任务指派按树内名字解析**：`team_task_create` / `list` / `update` 中的 `owner` 接受 `lead`、从根算起的斜杠名（如 `reviewer/checker`）或 Session id，工具内部通过 `ctx.subagents.resolveName()` 解析并在输出时折叠为 `owner: ownerName ?? ownerId`；只有 root（`lead`）可执行 `reassign` 将任务指派给自身或任意可达 continuable 后代，其他成员对 `ready` 任务自行 `claim`（`packages/team/agent-team/src/task-board.ts:142`-`202`, `:232`-`238`）。
- **任务板变化不唤醒等待**："`Task changes do not end wait_agent calls, add inbox messages, or start idle agents. Use send_message when another agent needs to act on a task.`"（`tool-agent-team/src/index.ts:33`）——修改、认领或完成任务只追加 `team/task` 到 Lead 日志，不触发 `agent/inbox/inserted`；必须显式 `send_message`。
- **任务板是 CAS 工作流**："`Shared-task workflow is list, get, claim with the current revision, perform the work, then complete.`"——`team_task_update` 强制带 `expected_revision`（过期报 `TEAM_TASK_STALE_REVISION`）；`team_task_list` 支持分页与 `ready` / `owner` / `unowned` / `status` 过滤，每行返回 `ready` 与 advisory `writeScopeWarnings`。
- **任务就绪不自动开工**："`Task readiness never starts an owner.`"——blocker 全部 `completed` 后任务变为 `ready`，但系统不会替任何 owner 开新 turn。

**可写接口**（`packages/team/tool-agent-team/src/index.ts` 的 `team_task_create` / `team_task_list` / `team_task_get` / `team_task_update`）：

```json
{ "name": "auditor-a", "description": "审计 01-05 页引用", "prompt": "..." }
{ "subject": "fix-out-of-bounds", "description": "修复全部越界引用", "blocked_by": ["t1","t2"],
  "write_scopes": ["_digested/delegation-and-orchestration/"] }
{ "task_id": "t3", "expected_revision": 2, "action": "claim" }
```

## 子 Agent 能否继续启动子 Agent？

Team 不再引入单独的角色限制机制：无论 Lead 还是 teammate，能否再启动子代理完全取决于 **subagent 深度预算与工具面**（见 [`02`](./02-bounded-delegation-with-fresh-and-forked-subagents.md) 与 [`composition/06`](../preset-composition-and-contract-placement/06-depth-concurrency-and-capacity-limits.md)）。当 `maxDepth > 1` 且子代理按 `name` 创建更深一层 continuable 后代时，整棵树沿共享根获得斜杠路径地址（如 `auditor-a/helper`），只要根启用了 `team/mode`，任意层级的 continuable 后代都可以读取并参与同一个任务板，也可经 `send_message` 跨分支直接联系。反之，在默认 `maxDepth = 1` 下，depth-1 teammate 无法再创建下级 child，任务就绪同样不会自动启动任何 Agent。

## 质量保障：不会自动发现错误并自动重派

Agent Teams 依然没有独立的 Reviewer、Evaluator 或自动质量门禁。一个 teammate 变成 `inactive` 只表示没有 turn 在执行；任务变成 `completed` 只表示 owner 或 Lead 提交了状态转换。系统既不会因结果不满意自动 re-kickoff，也不会维护自动重试计数。

质量保障必须由 Lead 组织成显式工作流：**定义验收条件 → 委派执行 → 读取产物 → 独立复核或运行测试 → 通过则 complete，不通过则 reopen/reassign 或 `send_message` 给出缺口说明 → 再复核**。共享工作区使执行者与复核者的文件改动对所有成员即时可见，`FS_STALE_VERSION` 版本守卫保护不了 bash / formatter / 脚本覆盖——最终一致性由 Lead 审查最终 diff 并执行校验命令兜底。

![Agent Teams 质量闭环](./figures/team-quality-loop.svg)

## 走查：一次完整的团队会话

场景：**交叉复核本专题上千条 `path:line` 引用并修复越界**。

| 任务 | blocked_by | write_scope | 期望产物 |
|------|-----------|-------------|---------|
| audit-01-05：抽查 01-05 页引用 | —（天然并行） | 只读 + 示例报告文件 audit-01-05.md | 可疑行号清单 |
| audit-06-09：抽查 06-09 页引用 | — | 只读 + 示例报告文件 audit-06-09.md | 可疑行号清单 |
| fix-out-of-bounds：修复越界 | audit-01-05、audit-06-09 | 专题各页 | `ref-sweep` 零越界 |

![一次 agent-teams 会话的走查](./figures/team-session-walkthrough.svg)

1. **开启 Team 模式**：会话菜单打开 Use Agent Teams（`team/mode { enabled: true }`）——下个 step 起 `team:policy` 与 4 个 `team_task_*` 工具激活；当前根是 `lead`。
2. **Lead 用 `subagent` 创建两个具名成员**：`name: "auditor-a"` 与 `name: "auditor-b"`（不需要 Lead 对话历史，若需要继承已完成轮次的评审则换 `subagent_fork`）。
3. **用 `team_task_create` 建三张任务**：两个 audit 无依赖、fix 用 `blocked_by` 汇聚二者并登记不相交的 `write_scopes`（advisory 非锁）。
4. **各自 `claim` 与协同写文件**：`auditor-b` 写 `docs/` 时若碰上并发编辑触发 `FS_STALE_VERSION`，按协议 read → rebase → retry。
5. **`send_message` 跨树沟通**：`auditor-b` 用 `send_message({ agent: "lead", message: "..." })` 回报可疑行号；同树内成员也可直接按名跨分支发消息。
6. **Lead 用 `wait_agent` 等待 inbox 事件**：注意只有 `send_message`、child settle notice 或用户 steer 会结束 `wait_agent`；任务 `complete` 本身不发通知也不结束等待。醒来后调 `list_agents` 与 `team_task_list` 对账。
7. **就绪不派工，Lead 收尾**：两个 audit `completed` 后，fix 从 `blocked` 变为 `ready`；Lead 领下 fix 改引用、审 diff、跑 `ref-sweep`，等齐必需队友后交出最终答复。

## POLICY 的四条硬纪律

`team:policy`（`packages/team/tool-agent-team/src/index.ts:27`-`33`）：

1. **共享工作区与 advisory write scopes**：所有成员共享工作目录且改动立即可见；拆分写域与登记 `write_scopes`，但写域重叠只是警告不是锁，受冲突时按 read/edit/write 的 `FS_STALE_VERSION` 重试（bash/脚本除外）。
2. **统一命名与权限分工**：`owner` 使用 `subagent`/`subagent_fork`/`list_agents` 返回的名字；只有 root 可 `reassign` 给自己或 continuable 后代，其余成员自行 `claim` ready 任务。
3. **就绪与等待边界**：`Task readiness never starts an owner.`；`Task changes do not end wait_agent calls, add inbox messages, or start idle agents. Use send_message when another agent needs to act on a task.`
4. **Lead 收尾门槛**："`The root agent must wait for required teammates before giving the final answer.`"

## 持久语义：跨崩溃的协调状态

`team/mode` 与 `team/task` 全部写入 Lead Session 的事件日志，先 append 后 flush，flush 成功才算提交成功（`packages/team/agent-team/src/journal.ts:62`-`74`；历史日志里的 `team/member` 与 `team/message/*` 保持只读兼容但无活跃生产者）。消息持久化完全归普通 subagent inbox 与目标 Session（崩溃/重开后可通过 `send_message` 按名冷恢复对应成员）。

## 常见误解

| 你以为 | 实际上 |
|---|---|
| 开 Team 会禁用 `subagent`/`subagent_fork` | 不再禁用；Team 已并入标准 subagent 树，teammate 直接用 `subagent`/`subagent_fork` 创建 |
| 任务 `ready` 会自动开工 | readiness never starts an owner；需由成员 `claim` 或 `send_message` 唤醒 |
| 队友完成任务后会唤醒正在 `wait_agent` 的 Lead | 任务板变更不产生 inbox 输入；必须用 `send_message` 或等子代理结算通知 |
| `write_scopes` 是写锁 | 只是 advisory 警告；bash/脚本不受文件版本守卫保护 |
| 历史 `team/member` 成员还能直接被指派 | reassign 授权读取当前活体 root 下的 `listDescendants`，历史名册不授权 |

## 源码入口

| 路径 | 一句话 |
|---|---|
| `packages/team/tool-agent-team/src/index.ts` | `TEAM_POLICY` / `team:policy` 动态段与条件工具注册，以及四个共享任务工具与按名解析的 `owner` 字段 |
| `packages/team/agent-team/src/index.ts:46`-`118` | `TeamService`、`@Remote setEnabled`、`maxTasks` 与 `defaultEnabled` |
| `packages/team/agent-team/src/task-board.ts:141`-`238` | CAS 状态机、root-only `reassign` 与 `resolveAssignee` |
| `packages/team/agent-team/src/journal.ts:62`-`74` | Lead 日志 append + flush 事务 |
| `packages/bundle/base/cordis.patch.yml` | base 中的默认挂载与配置（`id: agent-team`、`id: tool-agent-team`，`defaultEnabled` 默认关闭） |
| `packages/team/agent-team/README.md` | 包级设计决策与 Session 级 `team/mode` 文档 |
| [`../../experimental/02-agent-teams.md`](../../experimental/02-agent-teams.md) | 领域服务、投影折叠与 UI 落点机制深挖 |
