# 02 · 服务端 API、类型、事件与 UI

## `ctx.agentTeams` 保留与删减对照

新版 [TeamService](../../../packages/team/agent-team/src/index.ts) 仅负责模式切换与共享任务板，成员与消息职责全部转交给 [SubagentRuntime](../../../packages/subagent/subagent/src/index.ts)（`ctx.subagents`）。

### 保留与新增方法（`ctx.agentTeams`）

| 方法签名 | 说明 |
|---|---|
| `isEnabled(caller: Agent): boolean` | **新增**。通过 `ctx.subagents.rootOf(caller)` 读取树根是否开启 Team 模式 |
| `setEnabled(agent: Agent, enabled: boolean, signal?: AbortSignal): Promise<void>` | **新增（`@Remote`）**。仅允许根 Agent 调用（否则抛 `TEAM_LEAD_REQUIRED`）；内存生效后 `flush` 持久化 |
| `createTask(caller: Agent, request: CreateTeamTaskRequest, signal?: AbortSignal): Promise<TeamTaskView>` | **新增 `signal` 参数**；内部自动通过 `rootOf(caller)` 定位根日志 |
| `getTask(caller: Agent, id: TeamTaskId): TeamTaskView` | 未开启时抛 `TEAM_DISABLED` |
| `listTasks(caller: Agent): TeamTaskView[]` | 返回非 `deleted` 任务列表 |
| `updateTask(caller: Agent, request: UpdateTeamTaskRequest, signal?: AbortSignal): Promise<TeamTaskView>` | **新增 `signal` 参数**；`owner` 仍传 `SessionId` |

### 已删除的 `ctx.agentTeams.*` 方法及替代方案

| 已删除方法 | 替代写法 | 注意事项 |
|---|---|---|
| `spawnTeammate(caller, req)` | `await ctx.subagents.startActivation(spec)` | `spec` 直接传 `{ parent, provider, label, name?, prompt, delivery, signal }`；返回 `SubagentActivation { childId, name, result, dispose() }` |
| `sendMessage(sender, req)` | `await ctx.subagents.sendMessage(sender, targetId, content, { signal })` | 名称转 `SessionId` 先调 `await ctx.subagents.resolveName(caller, name, signal)`；返回 `MessageId`，不唤醒创建祖先 |
| `interrupt(caller, targetId)` | `ctx.subagents.interrupt(targetId, { kind: 'ancestor', agent: caller })` | 同步返回 `void`；用户/宿主强制停止传 `{ kind: 'user' }` |
| `membership(agent)` / `tryMembership(agent)` | `ctx.subagents.rootOf(agent)` | 返回整棵 subagent 树的根 `Agent`；不在树内抛 `SubagentError('UNAUTHORIZED')` |
| `listMembers(caller)` | `await ctx.subagents.listDescendants(root.id, signal)` | 列出整棵树多级后代条目 `SubagentDescendantListEntry[]` |
| `waitForChange(...)` | **无直接等价方法** | 等任务执行完成改 `await activation.result`；UI/插件响应任务板变更改订阅 `agentTeam` 投影或 `session/event` 中的 `'team/task'` / `'team/mode'` |

## TypeScript 类型与错误码变更

### 类型变更（`@deepseek-ai/dsh-agent-team` 及 `./types` / `./client`）

- `TeamTaskSnapshot` / `TeamTaskView`：新增可选字段 **`readonly ownerName?: string`**。Host 逻辑授权与比较继续用 `ownerId`；UI 展示用 `ownerName ?? ownerId`。
- `TeamProjection`：**移除 `members` 字段**，简化为 `{ enabled: boolean; tasks: TeamTaskView[]; failure?: string }`。
- **已删除类型**：`TeamMemberProjection`、`TeamMembership`、`TeamMemberView`、`SpawnTeammateRequest`、`SpawnTeammateResult`、`SendTeamMessageRequest`、`SendTeamMessageResult`、`TeamWaitResult`。
- **保留只读兼容类型**：`TeamMemberSnapshot`、`TeamMemberPhase`、`TeamMessageSnapshot`、`TeamMessageSource`（仅用于历史日志解码）。

### `TeamError` 关键错误码

- `TEAM_DISABLED`：根 Session 未启用 Team 模式时调用任务读/写方法。
- `TEAM_LEAD_REQUIRED`：非根代理调用 `setEnabled` 或 `updateTask({ action: 'reassign' })`。
- `TEAM_TASK_PERSISTENCE_UNCONFIRMED`：日志已 append 但 `flush` 失败或无监听者，**切勿直接重试写操作，应先读取确认是否已落地**。
- `TEAM_TASK_STALE_REVISION`：CAS `expectedRevision` 过期。
- `TEAM_MEMBER_NOT_FOUND`：`reassign` 目标不是同一棵树的根或可继续后代。
- `TEAM_INVALID_CONFIG`：传入了已删除配置键或非法 `maxTasks`。

## 持久化事件（`SessionEventMap`）

| 事件 | 状态 | 行为 |
|---|---|---|
| `'team/mode'` | **新增必读事件**（`{ enabled: boolean }`） | 仅写根 Session；旧版本读取器会拒绝它 |
| `'team/task'` | **继续使用**（`version: 2`，含可选 `ownerName`） | 仅写 Lead 根 Session；flush 确认后才算提交成功 |
| `'team/member'` | **历史冻结** | 不再新写、不再投影；成员发现全由 `subagent/catalog` 负责 |
| `'team/message/queued'` / `'delivered'` | **历史冻结** | 不再新写、不再投递；新消息使用 `subagent` 的 `agent-message` |

> **历史兼容规则**：未记录过 `team/mode` 但已有历史 `team/task` 事件的旧会话，Replay 时投影仍视为 `enabled: true`；全新会话（含普通 `subagent_fork`）默认 `enabled: false`。

## Web Client 导出与 UI 插槽

见 [packages/client/ui-agent-team/src/client/index.ts](../../../packages/client/ui-agent-team/src/client/index.ts) 与 [mount.ts](../../../packages/client/ui-agent-team/src/client/mount.ts)：

- **`TeamActionProps` 移除，替换为 `TeamBoardProps`**（`./client` 导出 `inject`、`TeamBoardProps`、`TeamKey`、`apply`）。
- **插槽位置**：任务板挂载至 **`conversation.session.header.actions.subagent.footer`**（`id: 'agent-team'`），仅在根会话显示；开关挂载至 `conversation.input.model.options`；禁用确认挂载至 `shell.overlay`（`id: 'agent-team.disable'`）；命令提示在 `conversation.chat.commandview`（`key: 'team'`）。
- **Remote RPC**：`remote.agentTeams` 仅保留 `setEnabled(sessionId, enabled)`，前端任务读取统一走 `useProjection('agentTeam')`。

## 参考源码

- Team 服务与类型：[packages/team/agent-team/src/index.ts](../../../packages/team/agent-team/src/index.ts) · [types.ts](../../../packages/team/agent-team/src/types.ts) · [task-board.ts](../../../packages/team/agent-team/src/task-board.ts) · [projection.ts](../../../packages/team/agent-team/src/projection.ts) · [error.ts](../../../packages/team/agent-team/src/error.ts) · [client.ts](../../../packages/team/agent-team/src/client.ts)
- Subagent 替代服务：[packages/subagent/subagent/src/index.ts](../../../packages/subagent/subagent/src/index.ts) · [types.ts](../../../packages/subagent/subagent/src/types.ts)
- Client UI：[packages/client/ui-agent-team/src/client/index.ts](../../../packages/client/ui-agent-team/src/client/index.ts) · [mount.ts](../../../packages/client/ui-agent-team/src/client/mount.ts) · [TeamBoard.tsx](../../../packages/client/ui-agent-team/src/client/TeamBoard.tsx)
