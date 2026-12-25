# 04 · 工业标杆反向拷问：DSH 仓内自践、七大真缺口与团队落地路线

[← 返回主回答](./answer.md) · [← 硬核源码拆解](./03-hardcore-internals-five-subproblems.md)

一线实战团队（Cursor SQLite Swarm、OpenAI Harness Engineering、Carlini 16-Agent 编译器、Stripe `Minions`、Balyasny `BAMAgent`）给行业划出了 2026 年的现实底座。拿这些标杆反向拷问 DSH，能清点出两份同样扎实的账单：**一份是 DSH 自己仓内已经跑通的 Harness Engineering 做法，另一份是绝不能拿“插件化”遮掩的七大真实缺口。**

---

## 一、DSH 自身仓库，就是一线 Harness Engineering 原则的活体样本

DSH 不只是一个 Agent 运行时——它自己就是一个主要由 Coding Agent 协作维护的 400+ 包大仓，仓内治理与业界一线经验高度同构（各项细节在兄弟 FAQ 各有唯一归属家，此处仅作对照索引）：

| 一线实战标杆 | 解决的痛点 | DSH 仓库内的原生对应物 | 延伸深读 |
|---|---|---|---|
| **OpenAI Harness Engineering**：砍掉巨型 `AGENTS.md`，压回短目录地图 + 带修复指令的架构 linter | 长手册必腐烂且无法自动校验 | 根 [`AGENTS.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/AGENTS.md) 词数上限门禁 + `doc-budgets` + 100+ `verify-*.ts` 与 `run-gates.ts`（同时实测也暴露出抑制标记审计盲区） | [FAQ 04](../04_root-entry-doc/answer.md) · [FAQ 32](../32_quality-gates-limits-and-bypass/answer.md) |
| **Cursor `Field Guide` 环境留痕（Stigmergy）**：用受行数约束的紧凑共享备忘录防裂脑 | 靠群聊同步必爆上下文，靠静态留痕让后来者自动对齐 | `.agents/notes/`（只记持久设计取舍与 `Alternatives considered`、同 PR 强制取代检查、过时移入冻结 `archived/` 移出搜索面）+ 17 对生成目录门禁 | [FAQ 20](../20_agent-note-quality-bar/answer.md) · [FAQ 22](../22_spec-drift-and-context-rot/answer.md) |
| **Carlini 测试输出重构**：压掉万行刷屏日志，只吐紧凑错误摘要守住上下文 | 工具输出必须面向 LLM 消费而非人类终端 | `spill` 自动外置大输出 + `compaction-tool-result-pruner` 优先剪枝旧结果 + `tool-agent-team` 刻意用无缩进紧凑 JSON 省 token + `snapshots/` 无 Key 录制回放 | [FAQ 21](../21_recorded-session-snapshots/answer.md) · [FAQ 29](../29_keyless-meaning-boundaries/answer.md) |
| **Stripe `Minions` Blueprint**：用确定性代码节点包裹局部概率 Agent + 硬止损 | 不让模型控制不该由模型决定的外层流程与无限重试 | `workflow-ptc`（沙箱 JS 确定性控制流 + `maxTotalAgents` 硬停）+ `tool-ralph`（部署方写死脚本与 `maxRounds` 上限）+ `guard` 重复调用提醒与超时中止 | [FAQ 27](../27_runtime-orchestration-choice/answer.md) · [`02`](./02-dsh-multiple-forms-for-swarm.md) |
| **Balyasny `BAMAgent`**：集中底座 + 联邦定制 + 跨厂商路由 + “控制围在模型外” | 权限、沙箱与验收绝不因模型变强而放松 | `dsh-base` 集中底座 + Profile/Bundle/Preset 联邦叠层 + `subagent-claude-code`/`codex`/`acp`/`oar` 跨产品纳编 + `sandbox`/`approval`/`auto-review` 外置于模型 | [FAQ 26](../26_harness-distribution/answer.md) · [`03`](./03-hardcore-internals-five-subproblems.md) |

---

## 二、绝不粉饰：DSH 相对前沿 Swarm 标杆的七大真实缺口

逐篇核对 DSH 各包的 `Known Limitations and Deferred Work` 与源码，下面七块短板是当前真实存在的边界：

### 缺口 1 · 无内建高并发 VCS，且模型侧 `tool-subagent` 创建期不分配 Worktree

- **事实依据**：[`docs/subsystems/subagent.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/subsystems/subagent.md#capabilities-and-activation-requests) 显示 Host `SubagentStartRequest` 虽有 `cwd` 字段，但模型侧 `tool-subagent` **不传 `cwd`**，子代理默认继承父目录；[`dsh-agent-team`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/team/agent-team/README.md#known-limitations-and-deferred-work) 明示“单进程、共享检出、无 worktree/合并/文件锁”；[`worktree`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/subsystems/worktrees.md) 仍处实验态且靠会话内显式 `enter_worktree`。
- **实际影响**：3–8 人小队可靠“不重叠 `writeScopes` + 各自调 `enter_worktree`”跑稳；面对 Cursor SQLite 那种千提交/秒级高并发写同仓（热文件锁止拆解 + 中立冲突裁决 Agent），单机 DSH 扛不住，必须由外部 VCS 调度层承接。

### 缺口 2 · 无强制“公共板 + 禁私信”，缺跨成员通信拓扑图回放

- **事实依据**：`ctx.subagents.sendMessage()` 允许同树任意成员点对点发信；[`ui-agent-team`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/client/ui-agent-team/README.md#known-limitations-and-deferred-work) 明确不展示消息时间线；[`ui-subagent`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/client/ui-subagent/README.md#known-limitations-and-deferred-work) 的 `@` 仅插纯文本标签，且非正常完成的不活跃状态（失败、取消、拒答、token 耗尽）被归为同一类。
- **实际影响**：单个成员内部查账极细（`ui-trajectory`），但跨成员交互的全局复盘能力弱，缺少 Antigravity 那种可回放的 `@mention` 通信权重图。

### 缺口 3 · 无一键开箱的独立验收闭环（`@verifier` / 对抗审计 / 评估驱动续跑）

- **事实依据**：[`tool-ralph`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/experimental/tool-ralph/README.md#known-limitations-and-deferred-work) 第一条已知局限即明言“完成是 Worker 自报，独立评估器驱动续跑暂缓”；`agent-team` 标 `completed` 不会强制跑联调测试；`hook-protocol` 虽已支持退出码 `2` 阻断，但 `continue: false` 暂未实现全轮硬停。
- **实际影响**：零件齐全（只读 `preset`、`hooks-claude-code`、`agent/turn-stopping`、`auto-review`、外部 `claude-code`/`codex` 交叉评审），但最后那道“验收不过打回重做”的线必须由团队自己接上。

### 缺口 4 · `workflow-ptc` 纯内存态，无持久化 Checkpoint / Journal

- **事实依据**：[`workflow-ptc`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/workflow/workflow-ptc/README.md) 跑在一次性沙箱 Node 子进程里，虽然 Chat 里落盘了 `tool-workflow/run-*` 展示中断事实，但引擎本身无断点日志；崩溃或取消只能整批重跑。[`session-auto-resume`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/experimental/session-auto-resume/README.md) 也不自动续跑中断的子代理。

### 缺口 5 · 无自动任务派单、无 `@monitor`，成员失败或退出不自动释放任务所有权

- **事实依据**：[`dsh-agent-team`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/team/agent-team/README.md#known-limitations-and-deferred-work) 明确两点：任务就绪绝不自动唤醒负责人（刻意取舍）；且不活跃、打断、进程退出或失败都**不会自动释放任务所有权（`No automatic ownership release`）**，也没有内置 `@monitor` 停滞检测。任务一旦卡死在 `in_progress`，需 Lead 显式重分配。

### 缺口 6 · 单 Host 进程边界 + 无原生跨组织 A2A 协议

- **事实依据**：`maxActiveSubagents` 槽池、`agent-team` 活体根权限、`im` 存储域与 `jobs-local` 均为单进程边界；开放协议面覆盖 **MCP** 与 **ACP**，仓库内**无原生 A2A（Agent2Agent）协议实现**。跨企业或跨集群协作需外挂企业网关与独立适配器。

### 缺口 7 · 缺跨树费用/token 熔断，且外部子代理无进程池

- **事实依据**：`maxActiveSubagents` 只限并发槽位不限总 token/费用；`ralph` 仅限轮数不限预算；`subagent-dsh-sdk`、`subagent-acp`、`subagent-claude-code`、`subagent-codex` 均采用“一次委派冷启一个全新进程”，强隔离的代价是冷启耗时与载荷体积（如 `subagent-claude-code` 解包约 325 MB）。

---

## 三、四类团队怎么用 DSH 最顺手？（直接按场景套配方）

| 你的真实团队场景 | 推荐直接怎么用 DSH | 必须顺手补上的 2 件配套 |
|---|---|---|
| **团队 A · 日常中大型编码研发（档 1–档 2）** | **把 DSH 当主力工作台**：`Standard` / `PTC` 主线单写 + 只读 `preset` 子代理查资料审 Diff；需要多模型交叉挑刺就挂 `subagent-claude-code` / `codex` | ① 仓内配短 `AGENTS.md` + 秒级非零退出验证命令（[FAQ 07](../07_borrowing-dsh-harness-idea/answer.md)）；② 高敏环境挂 `hooks-claude-code` 或开 `auto-review` |
| **团队 B · 批量只读审计、迁移扫描、多源汇总（档 3）** | **用 `workflow-ptc` 写确定性流水线**：优先用 `pipeline()` 消除木桶短板，给每个 `agent()` 配 `outputSchema` 强制吐合法 JSON，由 JS 聚合总表 | ① 控制单批在几十分钟内完成（避免内存态断电重跑）；② 若需跨天断点续跑，改由外层队列驱动 DSH SDK |
| **团队 C · 3–8 人模块化并行小队（档 4）** | **显式拼齐“看板 + 隔离 + 门禁”三件套**：根会话开 `agent-team` + 启用 `forge-bundle` / `worktree` + `sandbox-policy-git`（要求并行写队友先 `enter_worktree`）+ 挂退出码 `2` Hook 或 `agent/turn-stopping` 测试门禁 | ① 提前划清不重叠 `writeScopes`，指定集成者合并前跑全量回归；② 提示词写明“改完必须 `send_message` 喊醒下家”，不指望看板自动派单 |
| **团队 D · 企业级 7×24 平台（BAMAgent 式）或百人并发写（Cursor 式，档 4–5）** | **让 DSH 退居二线当标准发动机**：外层自建高并发 VCS、Worktree 池、持久化任务队列、专有评测路由、费用熔断与合规人工审批台，内层通过 **TS/Python SDK、ACP Server 或 `dsh headless --json`** 拉起沙箱化 DSH Worker | ① 用 Profile + 有序 Patch 固化每类 Worker 的最小工具集；② 为每个并发进程配独立 `dshHome`，把“控制围在模型外”落到 OS 与网络边界 |

> 核验状态见 [核验基线登记](../00-baseline.md)。
