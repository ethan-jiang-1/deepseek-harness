# 02 · 不止 `agent-team`：DSH 的四个角色位与八种实战形态

[← 返回主回答](./answer.md) · [← 先看运转剧本](./01-mental-model-and-playbooks.md)

很多人评估 DSH 的多 Agent 能力时，会直接拿 Web 菜单里的 **Agent teamwork** 开关去单挑 Antigravity `/swarm` 或 Claude Code Agent Teams——结果往往低估了 DSH 一大半。

由于 DSH 底层是“一切皆插件 + 能力接缝 + Profile 叠层”，它在同一套仓库里按任务量级演化出了 **4 个角色位、共 8 种截然不同的干活形态**。下面按“从轻到重”的顺序逐个拆开，告诉你每种形态长什么样、适合什么活、怎么挂出来。

![DSH 八种多 Agent / Swarm 形态与工业六档编排谱系对位图](./figures/dsh-eight-forms-spectrum.svg)

---

## 角色位一 · 极致省上下文的单兵（先消灭 90% 的伪并发）

一线实证已经反复证明：**紧耦合、强串行的活，硬拆给 5 个 Agent 只会越拆越慢、越拆越烂。** 在拉第二个人之前，DSH 先把单兵的上下文效率压到极致。

### 形态 1 · 单会话内存压缩循环（`PTC` + `spill` + `compaction` + `goal`）

- **通俗理解**：就像让一个老工程师直接写一小段脚本去翻日志、筛文件，而不是把 50 万行原始日志全打印出来贴满办公桌。
- **怎么拼**：切到 `PTC` 预设（[`tool-registry-ptc`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/core/tool-registry-ptc/README.md)）后，模型写一段 TypeScript 在受限 Node 沙箱内连续调十几次工具，中间数据全留在沙箱内存里，只把精炼结果带回主对话；普通 `Standard` 模式下则靠 [`spill`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/spill/README.md) 把超大工具输出自动落盘留指针、[`compaction`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/compaction/README.md) 先剪枝再压缩，长任务叠加 [`goal`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/goal/README.md) 自动续跑。
- **什么时候选**：凡是“只是嫌读文件太多会把上下文撑爆、但思路本身是一条线”的活，一律先用这一档。

### 形态 2 · 周期干净上下文重启（`experimental/ralph-bundle` + `tool-ralph`）

- **通俗理解**：解决“聊了 40 轮脑子发糊、总在旧试错死胡同里打转”的问题——每干完一轮就把代码存盘、写张简短交接单，换个全新脑子接着干（对应工业六档里的**档 1**）。
- **怎么拼**：挂载 [`tool-ralph`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/experimental/tool-ralph/README.md)。它底层是一段部署方写死的固定 `workflow` 脚本（模型只能传 `{ objective, maxRounds? }`，无权篡改循环或放宽校验），每轮派生一个 `inheritsParentContext: false` 的全新子代理，只允许跨轮传递一份不超过 `maxHandoffChars = 16384` 的五字段报告（状态、摘要、证据、下一步、阻塞点），工作区真实文件充当唯一长期记忆。
- **注意边界**：仅前台串行，且完成状态由 Worker 自报、无内置独立评估器。

---

## 角色位二 · 单机里的灵活小队长（轻协作 + 流水线）

确信单兵装不下、或者真的需要并行分摊时，DSH 在单 Host 进程内提供两把完全正交的工具，而且**两把可以在同一个会话里叠用**（日常选型岔口另见 [FAQ 27](../27_runtime-orchestration-choice/answer.md)）。

### 形态 3 · 树状助手、角色隔离与小队看板（`subagent` + `preset` + `agent-team`）

- **两种常见打法**：
  1. **只读助手打法（档 2，最稳）**：主线自己改代码，顺手派 1–2 个 `subagent` 去调研模块或审 Diff。通过给 `spawn` 传独立 `agentPreset`（利用 `isolate` realm 裁剪掉写工具）和 `agentOptions`（经 `ctx.subagentModelSelection` 白名单指定快模型或强模型），零写冲突。
  2. **敏捷小队打法（档 4）**：在根会话打开 **Agent teamwork**（无头/SDK 配 [`dsh-agent-team`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/team/agent-team/README.md) 的 `defaultEnabled: true`），全树自动拿到四把带乐观锁 CAS 的共享任务板工具（`team_task_*`），复用同一套 `list_agents` / `send_message` / `wait_agent` 和 8 槽池。随时关掉开关也保留历史任务和子代理。

### 形态 4 · 确定性脚本包裹概率工人（`workflow` + `workflow-ptc`）

- **通俗理解**：就像把 40 个文件丢上工厂流水线——工位之间不需要建群聊天，每个工位只负责把发到自己手里的那份材料处理完吐出标准 JSON，由外层确定性脚本做分流、去重和总装（对应**档 3**，思路与 Stripe `Minions` Blueprint 一脉相承）。
- **怎么拼**：[`dsh-workflow-ptc`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/workflow/workflow-ptc/README.md) 在受限 Node 子进程里跑模型现写的 JS 编排脚本，支持 `parallel()` 和无跨阶段屏障的 `pipeline()`，默认上限 `maxTotalAgents = 1000`、`maxItemsPerCall = 4096`，配合 `outputSchema` 强制子代理返回合法 JSON，且走 `delivery: 'caller'` 避免几百条完成通知冲垮主对话。

---

## 角色位三 · 跨产品“元包工头”与隔离工作台（DSH 独有杀手锏）

Antigravity 和 Claude Code Agent Teams 基本都把协作锁在自家产品运行时内部；DSH 因为把“谁执行子代理”和“代码在哪台机器跑”都抽成了可替换接缝，多出了两张极具差异化的牌。

### 形态 5 · 异构多产品联邦元底座（Meta-Harness）

在同一个 [`ctx.subagents`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/subsystems/subagent.md#the-provider-contract-subagentprovider) 接口下面，除了进程内 `spawn`/`fork`，DSH 仓库已经直接内置或实验提供了 **5 类跨进程/外部产品 Provider**：

| 你想请哪类外援？ | 挂哪个 Provider 包 | 隔离与权限特点 | 最实用的实战场景 |
|---|---|---|---|
| **再起一个完全独立的 DSH 进程** | [`subagent-dsh-sdk`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/subagent/subagent-dsh-sdk/README.md) | 独立进程 + 必须显式配隔离 `dshHome` + 自动清洗环境凭据 | 子任务需要另一套完整 Profile/插件树，绝不污染宿主内存 |
| **请真实 Claude Code 当外援** | [`subagent-claude-code`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/subagent/subagent-claude-code/README.md) | 官方绑定平台 SDK 无人值守查询，仅回最终答案，禁用 `AskUserQuestion` | **多模型去相关评审透镜**：主线写完请异构产品挑刺，打破单模型盲区 |
| **请真实 Codex 当外援** | [`subagent-codex`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/subagent/subagent-codex/README.md) | 官方绑定平台 app-server 独立线程，按 `permissionMode` 无人值守 | 同上：把 Codex 纳编为 DSH 树下的跨厂商交叉审查队友 |
| **请任意第三方 ACP Agent** | [`subagent-acp`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/subagent/subagent-acp/README.md) | 经 `ctx.subprocess` 启独立进程，ACP 线协议即边界，权限自动 `reject`/`allow` | 把团队自研或第三方 ACP Agent 纳入统一容量池与审计日志 |
| **一把工具按次切换多个外部 CLI** | [`experimental/subagent-oar`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/experimental/subagent-oar/README.md) + `tool-subagent-oar` | 内嵌 OAR 注册表，Profile 锁死各 CLI 的权限参数，模型只能选别名 | 一个 `subagent_oar` 工具统一路由多款本地 Coding Agent |

**为什么这张牌很值钱？** Cursor SQLite Swarm 和 Balyasny `BAMAgent` 都证明：单一模型家族存在同源盲区，跨模型交叉评审能把代码膨胀和漏判大幅压低。在 DSH 里，无需自写胶水，靠 Profile Patch 就能把这些外部 Agent 统一纳入同一套会话日志、同一套活跃槽池和同一套取消/安全诊断边界。代价是外部 Provider 均为**一次性独立进程、无进程池、不可续聊**。

### 形态 6 · 隔离执行世界替换（`worktree` + `ssh` + `exec-host` + `webworker`）

DSH 的文件系统（`ctx.fs`）、子进程（`ctx.subprocess`）与沙箱（`ctx.sandbox`）绑定在同一套执行世界上，换一层 Provider 就能把隔离做实：

- **本机独立 Git 分支隔离**：启用 [`experimental/forge-bundle`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/experimental/forge-bundle/README.md) 或独立挂 [`worktree`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/experimental/worktree/README.md) + `tool-worktree` + `sandbox-policy-git`。会话创建时或运行中调 `enter_worktree` 进入 `<repo>/.agents/worktrees/<name>`，写沙箱根同步迁移，会话归档时自动回收干净未引用的检出。
- **整包迁到远端 SSH 主机**：挂载 [`packages/ssh`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/ssh/README.md)（`ssh` + `fs-ssh` + `subprocess-ssh` + `sandbox-ssh`），控制面留本机，所有文件、Bash、PTY、LSP 与沙箱全跑在远端 POSIX 机器上。
- **一个 Host 挂载多台执行主机**：[`experimental/exec-host`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/subsystems/exec-host.md)（`local` / `ssh` / `ssh-config`）按目标主机在远端 worker thread 并发执行函数，握手协商远端 `bwrap`/`landlock` 围栏，且由 `fs-exec-host` 按主机与路径隔离文件观察状态。
- **零 Node 宿主的浏览器内存 VFS**：[`experimental/webworker-runtime`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/experimental/webworker-runtime/README.md) 可把整棵插件树装进浏览器 Web Worker 内存镜像运行（主要用于预览与回归测试）。

---

## 角色位四 · 退居二线的标准发动机与自进化底座

当并发规模超过单机 3–8 人小队，进入几十上百人 7×24 运行或需要企业级合规管控时，DSH 支持主动退居二线。

### 形态 7 · 无头引擎与事件驱动集群（`headless` / SDK / `acp` / `webhook` / `im` / `schedule`）

- **CLI 无头批跑**：`dsh headless --json` 可直接嵌入 Carlini 式外部 Shell/Worktree 循环或 CI 流水线；搭配 `experimental/auto-review`（`--permission-mode auto --approval-policy never`）与 `--session-id` 续跑即可组成受控无人值守 Worker 池（[`auto-review` Headless 监督](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/experimental/auto-review/README.md#headless-supervision)）。
- **TS / Python SDK 与 ACP Server**：[`packages/sdk`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/sdk/README.md)（JSON-RPC）和 [`packages/acp`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/acp/README.md) 让外部企业平台（如 BAMAgent 式集中底座）把高并发 VCS、Worktree 池、专有评测路由、费用熔断和人工审批台全握在自己手里，把每个沙箱任务下发给 DSH 执行。
- **7×24 外部事件入口与崩溃自愈**：[`webhook`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/subsystems/webhook.md)（`webhook-github` 验签直启根会话，可隔离在独立第二 WebServer 上）、[`im`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/experimental/im/README.md)（飞书/QQ 持久化 `seq`、幂等回执与 Dispatcher 路由）、`schedule`（定时唤醒）以及 [`session-auto-resume`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/experimental/session-auto-resume/README.md)（防崩溃风暴自愈）。

### 形态 8 · 运行时自省与自造插件（`Creator` + `extensions`）

借助 [`Creator`](../03_preset-modes-specialty/answer.md) 预设与 [`packages/extensions`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/extensions/README.md)（`cordis_inspect` + `Plugin Manager`），如果现成零件还差一块（例如团队强要求的“强制公共板插件”或“专属联调验收门禁”），开发者和 Agent 可以直接查询运行时服务并编写持久化 Cordis 插件挂上去，全程不改核心循环。

> 核验状态见 [核验基线登记](../00-baseline.md)。
