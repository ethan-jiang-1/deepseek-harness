# 03 · 工具、Prompt 与运行时语义

## 工具清单与参数变化（9 个 → 4 个 + 复用 Subagent 工具）

### 1. 工具归属拆解

- **`tool-agent-team`（仅在 `team/mode` 开启时条件注册，4 个工具）**：`team_task_create`、`team_task_list`、`team_task_get`、`team_task_update`。
- **已删除的 5 个 Team 工具**：`spawn_teammate`、Team 版 `send_message` / `list_agents` / `wait_agent` / `interrupt_agent`。全部改为复用 `@deepseek-ai/dsh-tool-subagent` 与 `@deepseek-ai/dsh-tool-subagent-control`。

### 2. 工具入参、出参与输出格式对照

| 工具 | `0.2.1-rc.5`（旧） | `0.2.2-rc.5`（新） |
|---|---|---|
| 创建成员 | `spawn_teammate({ name, description, prompt, context })` | `subagent({ name?, description, prompt })` / `subagent_fork(...)`；回执 `started subagent <name>`，元信息 `{ kind: 'activation', name }` |
| 发消息 | `send_message({ target, message })`（中间版用 `agent_id`） | **`send_message({ agent, message })`**（接受名称或 Session id；传 `target` / `agent_id` 会校验失败） |
| 中断成员 | `interrupt_agent({ target })`（或 `agent_id`） | **`interrupt_agent({ agent })`**（仅祖先有权限） |
| 列举成员 | `list_agents({ scope? })` 返回 `{ kind, id, label, parent, depth, reason }` | **`list_agents()` 无参数**，返回 `{ name, status, description? }`，文本行 `<name> [<status>] — <description>`；异常分支 `status` 为 `corrupt` / `unsupported` / `unavailable` |
| 过滤无主任务 | `team_task_list({ owner: "unowned" })` | **`team_task_list({ unowned: true })`**（`owner` 与 `unowned` 不能同时传） |
| 任务结果所有者 | 返回 `ownerId` | JSON 输出改为 **`owner`**（`ownerName ?? ownerId`） |
| 消息署名 | `Agent <Session id> sent a message:` | `Agent <sender-name> sent a message:` |

## 四条核心运行时语义差异（最容易导致“死等”或流程失效）

1. **任务板变更不再唤醒 `wait_agent`，也不再启动空闲成员**（见 [`tool-subagent-control` README](../../../packages/subagent/tool-subagent-control/README.md) 与 [`tool-agent-team` `TEAM_POLICY`](../../../packages/team/tool-agent-team/src/index.ts)）：
   - `wait_agent` 只监听**调用者自己的下一步 inbox**，结果仅返回 `{ timedOut: boolean }`，**`noProgress` 字段已彻底删除**。
   - 创建任务、完成任务、解除阻塞**不会**结束任何人的 `wait_agent`，也**不会**自动唤醒 `inactive` 成员。
   - **必须改造 Prompt/流程**：任何指派或交接任务的操作之后，必须显式调 `send_message({ agent, message })` 通知对方接手。
2. **默认预设关闭了 `interrupt_agent`**（见 [subagent-interrupt-default](../../../docs/upgrade-guide/v0.2.2-rc.1/subagent-interrupt-default/guide.zh.md)）：
   - `dsh-base` 与 Web 内置 `standard` / `cordis` / `ptc` preset 均对 `tool-subagent-control` 配置了 `interrupt: false`。
   - **恢复方式区分宿主**：`headless`/`sdk`/`acp` 等 base profile 可直接在 `cordis.patch.yml` 覆盖顶层 `id: tool-subagent-control`；而在 **`web` / `desktop`** 中顶层 Host 行是禁用的，必须完整覆写对应的 `preset-standard` / `preset-cordis` / `preset-ptc` 声明内 `delegation` 组的子行（改顶层 `tool-subagent-control` 无效）。
3. **跨分支直连、独立冷恢复与普通 fork 隔离**：
   - 同根任意深度的两个成员可直接 `send_message` 互发，无需 Lead 中转。
   - 给 `inactive` 成员发消息仅冷恢复该目标成员，不唤醒创建祖先；成员收尾不自动释放后代。
   - 普通 `subagent_fork` 产生的新会话不会继承父会话的 `team/mode`。
4. **SDK `session/resume` 与存储前向兼容**：
   - SDK `session/resume` 拒绝直接恢复子代理会话，必须恢复根（Lead）Session。
   - `0.2.2-rc.5` 写入的 `subagent/catalog` v3、`team/mode`、带 `ownerName` 的 `team/task` 均不能被旧版进程安全读取；共享同一存储目录的所有进程必须同步升级。

## Prompt / Skill / 夹具排查清单

1. 替换旧工具与参数：`spawn_teammate` → `subagent` / `subagent_fork`；`target`/`agent_id` → `agent`；`list_agents` 去掉 `scope`；`owner: "unowned"` → `unowned: true`；读取 `task.owner` 而非 `task.ownerId`。
2. 清理已废弃文本与命令：`/team on`、`/team off`、`noProgress`、`agent-team-profile`。
3. 更新录制回放夹具：`started subagent <name>`、`Agent <name> sent a message:`、新版 `list_agents` 行格式。

## 参考源码

- [packages/team/tool-agent-team/src/index.ts](../../../packages/team/tool-agent-team/src/index.ts)（4 个条件任务工具与 `TEAM_POLICY`）
- [packages/subagent/tool-subagent/src/index.ts](../../../packages/subagent/tool-subagent/src/index.ts) · [packages/subagent/tool-subagent-control/src/index.ts](../../../packages/subagent/tool-subagent-control/src/index.ts) · [wait-agent.ts](../../../packages/subagent/tool-subagent-control/src/wait-agent.ts) · [list-agents.ts](../../../packages/subagent/tool-subagent-control/src/list-agents.ts)
- [docs/tool-catalog.zh.md](../../../docs/tool-catalog.zh.md)
