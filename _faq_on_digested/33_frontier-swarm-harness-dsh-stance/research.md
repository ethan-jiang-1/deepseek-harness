# Research 33 · 外部问题背景摘要与 DSH 一手源码核验索引

[← 返回主回答](./answer.md)

本页留档本专题的触发问题背景摘要（采样日期：`2026-12-25`）以及本专题逐条核验过的 DSH 仓库一手源码、子系统规范与已落地 Agent Note 清单，保证整组专题完全自包含且每项结论均可回溯到权威源头。

---

## 一、外部触发框架摘要（2026-12-25 采样）

本专题源于对《Frontier Agent Swarm Harness 实战架构：五维工程、产品深拆与 2026 现实底座》（RE-03 研究卷第 2 章）的消化与对照，其核心议题可概括为四块：

1. **第一性原理**：一线实战团队（Cursor、Antigravity、Claude Code、OpenAI）共识认为 **`Context Efficiency` 远比 `Parallelism` 重要**——核心工程难题是如何让每个 Agent 精准拿到必须上下文、屏蔽噪音且不破坏彼此工作区。
2. **五维基础工程子问题**：State（外部化状态）、Communication（精准通信）、Scheduling（事件驱动休眠与调度）、Isolation（写隔离与冲突治理）、Verification（独立验收与确定性硬门禁）。
3. **双产品路线对比**：
   - **Google Antigravity**（Preview）：按跨度分级（Subagents / `/boost` / `/swarm` / `/teamwork`）、强制透明公共板 `@mention` 且禁私信、Event-driven `Waiting` 零输出休眠 + `@monitor` + `@mention` 通信权重 `Graph` 回放、独立工作副本与 `/teamwork` 四道对抗验收角色；
   - **Claude Code Agent Teams**（Experimental）：`Team Lead` + 3–5 `Teammates` + 本地共享 `Task List` + 本地 JSON `Mailbox` + `TaskCompleted`/`TeammateIdle` 退出码 `2` 硬拦截 Hook + `auto mode` 同伴转述防提权，同时明列 9 项已知局限（非交互 `-p`/SDK 不启团队、不适合同文件并发、无嵌套、缓存 TTL 5 分钟等）。
4. **工业实战底座与六档编排谱系**：Cursor SQLite Swarm（~1,000 commits/s VCS、裂脑/热文件/合并冲突等 5 类千提交专属失效治理、多模型去相关评审透镜与 `Field Guide` 环境留痕）、OpenAI Harness（~100 行目录地图 + 带修复指令的架构 linter + 每 worktree 独立可观测栈）、Carlini 16-Agent 编译器（面向 LLM 重构测试输出）、Stripe `Minions` Blueprint（确定性代码包裹局部概率 Agent + 2 轮 CI 止损）、Balyasny `BAMAgent`（集中底座 + 联邦定制 + 跨模型路由 + “控制围在模型外”），以及档 1 至档 6 的编排谱系。

---

## 二、DSH 一手源码与权威文档核验清单

### 核心架构与编排接缝

- [`docs/architecture.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/architecture.md) — 全插件架构、`Model-visible ⟺ Logged`、`ctx.sessionProjections`、Turn/Step 流程与扩展点总图。
- [`docs/subsystems/subagent.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/subsystems/subagent.md) — `ctx.subagents`、`SubagentProvider`、`SubagentStartRequest`、`AgentMessageSource` vs `SubagentSettledMessageSource`、层级命名与 `listDescendants()`。
- [`packages/subagent/subagent/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/subagent/subagent/README.md) 与 [`packages/subagent/subagent/src/index.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/subagent/subagent/src/index.ts) — `maxActiveSubagents = 8`（满槽直拒防死锁）、`maxDepth = 1`、冷恢复与目录版本演化。
- [`packages/subagent/tool-subagent/src/index.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/subagent/tool-subagent/src/index.ts) — 模型侧委派提示词（并行发起、只剩等待时直接结束 turn 严禁 `sleep`/轮询、Bash/格式化器并发写警示与集成者验收责任）。
- [`packages/subagent/tool-subagent-control/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/subagent/tool-subagent-control/README.md) — `send_message`、`list_agents`、`wait_agent`（精确调用方 inbox 等待）、`interrupt_agent` 与 `subagent:identity` 保 KV Cache 注入。
- [`.agents/notes/implemented/architecture/2026-10-22-subagent-tool-owned-communication.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/implemented/architecture/2026-10-22-subagent-tool-owned-communication.md) — 通信指导归属工具、自动结果交付归属管理器的实现决策。

### Agent Teams、Workflow、Ralph 与单会话状态

- [`docs/subsystems/agent-team.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/subsystems/agent-team.md) — `TeamTaskSnapshot`（CAS `revision`、无环 `blockedBy`、建议性 `writeScopes`）、`TeamProjection` 与历史名录/邮箱退场规范。
- [`packages/team/agent-team/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/team/agent-team/README.md) 与 [`packages/team/tool-agent-team/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/team/tool-agent-team/README.md) — `maxTasks = 256`、`defaultEnabled`、任务变化不唤醒空闲 Agent、Lead 与队友共享一致 `team:policy`/Schema 保前缀缓存、以及 8 项已知局限。
- [`.agents/notes/implemented/simplification/2026-10-29-team-task-only-projection.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/implemented/simplification/2026-10-29-team-task-only-projection.md) — Agent Team 投影主动弃用名录与邮箱、升至 Checkpoint v7 的简化决策。
- [`docs/subsystems/workflow.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/subsystems/workflow.md) 与 [`packages/workflow/workflow-ptc/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/workflow/workflow-ptc/README.md)（源码 [`src/index.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/workflow/workflow-ptc/src/index.ts)）— `maxTotalAgents = 1000`、`maxItemsPerCall = 4096`、无跨阶段屏障 `pipeline()`、`WorkflowError.fatal`、Chat 中断记录与纯内存边界。
- [`.agents/notes/implemented/architecture/2026-09-13-workflow-ptc-sandbox-reuse.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/implemented/architecture/2026-09-13-workflow-ptc-sandbox-reuse.md) — Workflow 复用沙箱化 Node PTC 进程运行时。
- [`packages/experimental/tool-ralph/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/experimental/tool-ralph/README.md) — 固定脚本周期清零重启循环、五字段有界交接报告与“Worker 自报完成、缺独立评估器”的明确局限。
- [`packages/goal/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/goal/README.md)、[`packages/todo/tool-todo/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/todo/tool-todo/README.md)、[`packages/spill/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/spill/README.md)、[`packages/compaction/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/compaction/README.md)、[`packages/context/session-reference/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/context/session-reference/README.md) 与 [`packages/experimental/timeline/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/experimental/timeline/README.md)。

### 异构多产品 Provider、隔离执行世界与外置平台载体

- [`packages/subagent/subagent-dsh-sdk/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/subagent/subagent-dsh-sdk/README.md)、[`packages/subagent/subagent-claude-code/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/subagent/subagent-claude-code/README.md)、[`packages/subagent/subagent-codex/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/subagent/subagent-codex/README.md)、[`packages/subagent/subagent-acp/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/subagent/subagent-acp/README.md)、[`packages/experimental/subagent-oar/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/experimental/subagent-oar/README.md) 与 [`packages/experimental/tool-subagent-oar/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/experimental/tool-subagent-oar/README.md)。
- [`docs/subsystems/worktrees.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/subsystems/worktrees.md)、[`packages/experimental/forge-bundle/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/experimental/forge-bundle/README.md)、[`packages/experimental/sandbox-policy-git/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/experimental/sandbox-policy-git/README.md) 与 [`.agents/notes/implemented/architecture/2026-11-18-linked-worktree-git-directory-grant.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/implemented/architecture/2026-11-18-linked-worktree-git-directory-grant.md)。
- [`packages/fs/tool-fs/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/fs/tool-fs/README.md)（`fs-observation-policy` 与 `ExecHostFiles`）、[`packages/ssh/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/ssh/README.md)、[`docs/subsystems/exec-host.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/subsystems/exec-host.md)、[`packages/experimental/webworker-runtime/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/experimental/webworker-runtime/README.md)。
- [`packages/sdk/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/sdk/README.md)、[`packages/acp/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/acp/README.md)、[`docs/subsystems/webhook.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/subsystems/webhook.md)、[`packages/experimental/im/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/experimental/im/README.md)、[`packages/experimental/session-auto-resume/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/experimental/session-auto-resume/README.md) 与 [`packages/extensions/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/extensions/README.md)。

### 验收门禁与可观测界面

- [`packages/experimental/hook-protocol/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/experimental/hook-protocol/README.md)、[`packages/experimental/hooks-claude-code/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/experimental/hooks-claude-code/README.md) 与 [`docs/tool-execution-pipeline.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/tool-execution-pipeline.md)。
- [`packages/experimental/auto-review/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/experimental/auto-review/README.md) — 独立评审策略、前缀缓存复用、防同伴/文件提权边界与 Headless 监督用法。
- [`packages/client/ui-agent-team/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/client/ui-agent-team/README.md)、[`packages/client/ui-subagent/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/client/ui-subagent/README.md)、[`packages/client/ui-workflow-run/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/client/ui-workflow-run/README.md) 与 [`packages/client/ui-trajectory/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/client/ui-trajectory/README.md)。

> 核验状态见 [核验基线登记](../00-baseline.md)。
