# 03 · 硬核源码拆解：DSH 怎么答 Swarm 五维工程，以及 6 条反直觉底层不变量

[← 返回主回答](./answer.md) · [← 多种形态全景](./02-dsh-multiple-forms-for-swarm.md)

前面两篇已经讲清了“怎么选、怎么转、有哪些形态”。这一篇专门留给想啃底层干货的架构师与插件作者——把 Frontier Swarm Harness 的五个基础工程子问题（State、Communication、Scheduling、Isolation、Verification）直接对齐到 DSH 一手源码、子系统规范与已落地的 Agent Note，看清它每一个反直觉取舍背后的真实工程考量。

![DSH 面对 Swarm 五大工程子问题的源码机制与边界映射](./figures/five-subproblems-map.svg)

---

## 一、State（外部化状态）：日志即真相、投影即读面，以及 `agent-team` 的主动大减法

### 1. 三层外置状态分工

DSH 从架构底座贯彻 **`Model-visible ⟺ Logged`**（[`docs/architecture.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/architecture.md#session-log)）：

1. **不可变事实日志（Append-only `SessionLog`）**：所有跨重启必须存活的事实——消息、工具调用、`team/task`、`team/mode`、`subagent/catalog`、`goal/change`、`workspace-root/change`、`hook/*`、`tool-workflow/run-*`——全走不可变追加日志与相邻代次迁移，绝不原地覆写历史代次。
2. **版本化纯投影读面（`ctx.sessionProjections`）**：由 `dsh-session-projection` 折叠已提交事件并持久化带版本号的 Checkpoint（`agentTeam`、`subagentCatalog`、`modelSelection`、`inbox`），服务与 UI 只读受控投影句柄，防止多份状态漂移。
3. **上下文卸压三件套**：[`spill`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/spill/README.md) 外置大文本、[`compaction`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/compaction/README.md) 先剪枝旧工具输出再总结重建 system head、[`session-reference`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/context/session-reference/README.md) 跨会话生成有界只读快照。

### 2. 硬核决策 #1：为什么 `agent-team` 主动废弃了名录与邮箱投影？

早期 DSH Agent Teams 在 Lead 日志里同时维护 `team/member`（名录）、`team/message/*`（团队邮箱）与 `team/task`（任务板）。但在 [`2026-10-29-team-task-only-projection.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/implemented/simplification/2026-10-29-team-task-only-projection.md) 中，DSH 做了一次极为果断的减法：

- **Checkpoint 升至 v7，主动忽略 `team/member` 与 `team/message/*` 载荷**（只保留历史解码，不再重建状态机也不再校验），彻底消除两套成员表与邮箱校验失败把当前任务板拖死的风险；
- **每个任务都是带 CAS `revision` 的全量快照**（[`docs/subsystems/agent-team.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/subsystems/agent-team.md#shared-task-dag)）：`team_task_update` 强制校验 `expectedRevision`（过期即报 `TEAM_TASK_STALE_REVISION`）；`blockedBy` 严禁成环或指向墓碑；单板上限 `maxTasks = 256`（已删墓碑不占额）；落盘未确认抛出 `TEAM_TASK_PERSISTENCE_UNCONFIRMED` 要求先读再试；
- **单会话状态绝不混用**：[`tool-todo`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/todo/tool-todo/README.md) 明确将 `todo_write` 锁死为单会话所有者，刻意拒绝 shared / swarm 作用域；需要带权重任务树、多档定时汇报（15m / 1h / 4h）与 `.timeline.json` 导出导入时，另由实验包 [`timeline`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/experimental/timeline/README.md) 独立承接。

---

## 二、Communication（精准通信）：保 KV Cache 的身份注入与严格归属分账

### 1. 硬核决策 #2：通信指导归工具、身份走运行期上下文、全员共享一致提示词

打开 [`2026-10-22-subagent-tool-owned-communication.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/implemented/architecture/2026-10-22-subagent-tool-owned-communication.md) 与 [`tool-subagent-control`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/subagent/tool-subagent-control/README.md)，能看到 DSH 在通信层对 **KV Cache 前缀稳定性** 的极致抠细节：

- **路径命名与不可伪造 ID 分离**：根恒为 `lead`，后代按创建链拼斜杠路径（`reviewer/checker`）；`ctx.subagents.resolveName()` 只负责把名字解析成 `SessionId`，**解析绝不授予权限**，所有消息、打断与任务改写一律校验活体 `Agent` 与同树 `SessionId`。
- **绝不靠改 System Prompt 告诉子代理“你是谁”**：`tool-subagent-control` 把身份与发信指引放进必需的运行期上下文 `subagent:identity`，系统提示词与工具定义保持父子逐字一致——这样 `subagent_fork` 派生出来时可以直接命中父代理的 KV Cache 前缀！同理，[`tool-agent-team`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/team/tool-agent-team/README.md#model-experience) 故意给 Lead 与所有队友发完全相同的 `team:policy` 与四把任务工具 schema，把“仅 Root 可重分配任务”的权限差压到执行期校验。
- **严格区分两类消息归属**（[`docs/subsystems/subagent.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/subsystems/subagent.md#messages-interruption-and-model-selection)）：成员主动调 `send_message` 落盘为 `AgentMessageSource`（`kind: 'agent-message', form: 'relay'`）；子代理结束时由管理器写的结算报告落盘为 `SubagentSettledMessageSource`（`kind: 'subagent-settled', form: 'notice'`，附精确 `stopReason`），绝不把运行时旁白记到子代理嘴上。`delivery: 'caller'` 则彻底屏蔽面向父会话的完成通知。
- **冷恢复不拉活中间祖先**：`sendMessage()` 发往已离线子代理时，管理器直接在该树的活体 Root 下将其冷恢复，中间已退出的创建者继续保持离线。

### 2. 与 Antigravity 的明确分叉

DSH 底层允许同树任意可达成员点对点 `send_message`，**没有 Antigravity 式“强制单一公共板 + 禁止 Worker 私信”的硬规则**；[`ui-agent-team`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/client/ui-agent-team/README.md#known-limitations-and-deferred-work) 也不画消息时间线。如果团队需要公共板纪律，目前只能靠提示词约定或自写插件拦截 `send_message` 落地。

---

## 三、Scheduling（事件调度）：零输出休眠、满槽直拒防死锁、崩溃防风暴

### 1. 硬核决策 #3：并发上限 `maxActiveSubagents = 8` 满额直接拒绝，绝不排队

在 [`packages/subagent/subagent/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/subagent/subagent/README.md#activation-capacity) 与 [`packages/subagent/subagent/src/index.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/subagent/subagent/src/index.ts) 里：

- 每棵子代理树共享活体槽池，默认 `maxActiveSubagents = 8`、`maxDepth = 1`（均为 volatile 配置可热调），Root 不占槽，启动中/活跃/收尾中/外部子代理均占槽；
- **满槽时直接报 `ACTIVATION_LIMIT_REACHED`（浏览器直发消息报 `subagent/delivery-unavailable`），刻意不进排队队列**——因为父代理可能正在等子代理，如果新建或冷恢复进队列阻塞等槽位，父子互相等待立刻形成线程池死锁。

### 2. 零输出休眠、拒绝自动 DAG 派单与 `workflow` / `auto-resume` 机制

- **事件驱动休眠**：[`packages/subagent/tool-subagent/src/index.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/subagent/tool-subagent/src/index.ts#L225) 直接在模型提示词中明禁 `sleep` 与轮询，要求只剩等待时立刻结束 turn（零输出 token），靠 inbox 通知自动开新 turn；需要同步等待时，`wait_agent` 只盯精确调用方的 next-step inbox，并记住同一次顶层调用已报过的 inbox ID，防止 PTC 脚本反复调用空转。
- **刻意不做任务解锁自动唤醒**：任务变更与 `team/mode` 切换绝不结束 `wait_agent`、不塞 inbox、不唤醒空闲成员——把状态账本和算力调度彻底解耦，防止重排依赖图时误拉起过时子代理。
- **`workflow-ptc` 失败隔离与致命传染**：[`docs/subsystems/workflow.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/subsystems/workflow.md#failure-discipline-workflowerrorfatal) 明确区分两类失败——单个子代理跑失败在 `parallel()`/`pipeline()` 里折为 `null` 不炸全局；而参数写错、超 `maxTotalAgents = 1000` / `maxItemsPerCall = 4096` 或取消则抛 `WorkflowError.fatal = true` 直接穿透组合器打断整批，绝不把脚本 bug 伪装成普通子代理失败。
- **硬核决策 #4：崩溃重启防风暴（`session-auto-resume`）**：[`packages/experimental/session-auto-resume`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/experimental/session-auto-resume/README.md) 用 `settleMs = 60000` 记录上次进程是否“站稳”——正常重启自动按 `concurrency = 2` 续跑中断会话；若上次启动不到 60 秒就崩（崩溃循环），立刻切换为 `unsettledPolicy: 'ask'` 弹恢复确认卡由人勾选，且**绝不自动标记和续跑子代理**，防止子任务无人认领或重复副作用。

---

## 四、Isolation（写隔离）：四层防御纵深与防 `.git` 伪造逃逸

DSH 从不把逻辑隔离混充安全隔离，按软到硬分成四层：

| 层级 | 源码机制 | 真正防住了什么 | 明确防不住什么 |
|---|---|---|---|
| **L1 逻辑能力** | Cordis [`scope`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/subsystems/scope.md) + `isolate` realm + `preset` | 裁剪掉某类子代理的工具与人设（如只读 Reviewer 无写工具） | 不是安全沙箱；同进程共享工作目录 |
| **L2 乐观版本检测** | [`fs-observation-policy`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/fs/tool-fs/README.md)（默认 `disabled: true`）+ `agent-team` `writeScopes` | 开启后写/改必须先读且版本未变，否则报 `FS_STALE_VERSION`；`writeScopes` 报重叠警告 | `writeScopes` 非锁；**Bash、格式化器与代码生成器直接绕过文件版本校验** |
| **L3 OS 写围栏** | [`sandbox-policy`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/sandbox/sandbox-policy/README.md) + `sandbox-local`（`bwrap`/Landlock/Seatbelt/ACL） | 把进程写操作硬围在会话 `workingDirectory` 与显式授权目录内 | 共享同一目录的并发子代理仍会互相改写工作区内文件；默认不围读 |
| **L4 物理/远端隔离** | [`worktree`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/subsystems/worktrees.md) + [`sandbox-policy-git`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/experimental/sandbox-policy-git/README.md)；`ssh` / `exec-host`；`subagent-dsh-sdk` / `acp` | `enter_worktree` 切换 `ctx.workingDirectory` 同步移动沙箱写根；`ssh`/`exec-host` 迁至远端机与远端 `bwrap`/`landlock`；`dsh-sdk`/`acp` 隔离完整进程与 `$DSH_HOME` | 模型侧 `tool-subagent` 无 `cwd` 入参（须子代理自调 `enter_worktree` 或 Host/SDK 传 `cwd`）；Windows 沙箱不支持额外可写目录授权 |

### 硬核决策 #5：`sandbox-policy-git` 的 6 条防伪造 `.git` 双向校验

在 linked worktree 里，`git add`/`git commit` 必须写入位于 worktree 外部的共享 `<repo>/.git` 目录，但 worktree 里的 `.git` 文件本身是 Agent 可写的。为了防止 Agent 篡改 `.git` 指针骗取宿主机任意目录写权，[`2026-11-18-linked-worktree-git-directory-grant.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/implemented/architecture/2026-11-18-linked-worktree-git-directory-grant.md) 规定必须同时满足 **6 条双向校验**才通过 `ctx.sandboxPolicy.registerWritableRoot` 临时授写权：

1. `<dir>/.git` 是普通文件且 `gitdir:` 指向存在的 `<common>/worktrees/<name>`；
2. `<common>/worktrees/<name>/commondir` 解析回 `<common>`；
3. `<common>/worktrees/<name>/gitdir` **反向**解析回 `<dir>/.git`；
4. `<common>` 既不包含 `<dir>` 也不在 `<dir>` 内部；
5. `<common>` 下真实存在普通 `HEAD` 文件、`objects` 与 `refs` 目录（拒绝符号链接）；
6. `<common>/worktrees/<name>` 不落在任何该会话本就可写的目录内（防止 Agent 自己伪造一整套 `worktrees/` 结构），且目录一切换就在 `workspace-root/change` 提交瞬间立即回收旧授权。

---

## 五、Verification（独立验收）：确定性拦截、防同伴提权评审与可观测证据

DSH 提供了五道可叠用的外置验收防线：

1. **原生类型化拦截**：`agent/pre-step`、`tools/pre-execute`、`tools/post-execute`、`agent/turn-stopping`、`ctx.tools.guard()`（详见 [FAQ 02](../02_hooks-vs-claude-code-codex/answer.md)）。
2. **退出码 `2` 兼容 Hook**：[`hook-protocol`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/experimental/hook-protocol/README.md) + `hooks-claude-code` / `hooks-codex` 完整实现退出码 `2` 阻断、回传 `stderr`、`deny > ask > allow` 合并与 `hook/*` 审计事件（同时坦承 `continue: false` 尚无全轮硬停、`updatedInput` 改写暂缓）。
3. **硬核决策 #6：`auto-review` 的防同伴/文件提权边界**：[`packages/experimental/auto-review`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/experimental/auto-review/README.md) 在每个原生与 PTC 内部工具调用前发独立 `REVIEW_POLICY` 评审（严格 JSON `low/medium/high` × `allow/deny`，按前缀复用 KV Cache）：
   - **信任源严格分层**：只有 `source.kind: 'user'` 的真实用户指令与直系父代理的委派指令能授权中危操作；仓库文件、工具输出、Checkpoint、历史继承提示和旁路会话一律只算“事实”，绝不能替用户批准危险动作；
   - 进程内子代理强制钉死 `approvalPolicy: 'never'`（被拒即终局不绕过），高危外泄动作无条件拒绝。
4. **结构化输出封口 + 异构评审**：带 `outputSchema` 的子代理调用 `structured_output` 校验通过即关闭后续输入防污染；挂载 `subagent-claude-code` / `codex` / `oar` 即可用异构模型做去相关交叉审查。
5. **细粒度观测与无 Key 回放**：[`ui-trajectory`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/client/ui-trajectory/README.md) 拆出 TTFT 与解码时长、逐步展示系统提示词与工具表增量 diff、内存态检视实时工具原始返回值；[`ui-workflow-run`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/client/ui-workflow-run/README.md) 折叠呈现阶段与中断事实；开发仓内则配合 `snapshots/` 无 Key 回放与机械门禁闭环。

> 核验状态见 [核验基线登记](../00-baseline.md)。
