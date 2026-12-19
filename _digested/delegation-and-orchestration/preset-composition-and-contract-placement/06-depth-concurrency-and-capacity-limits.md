# Depth, Concurrency and Capacity Limits · 深度、并发与容量边界

> 本页回答：一条链的纵向深度与横向容量分别由什么限制、哪一个先触发？DSH 的编排限制不是一个统一的“任务预算”。不同层分别限制递归深度、活体 Agent 数、workflow 并发、单次项目数、总子代理调用、owner 的后台 job 数量，以及 teams 的任务板上限（`maxTasks`）。一个组合请求的实际上限由这些边界中最先触发的一层决定。

> 源码核验入口：`packages/subagent/subagent/src/{index,child-agent,depth}.ts`、`packages/workflow/workflow-ptc/src/{index,runtime}.ts`、`packages/jobs/jobs-local/src/index.ts`、`packages/team/agent-team/src/{index,task-board}.ts`。

## 读完你能回答

- 纵向深度与横向容量分别被什么限制？
- 为什么调大一个预算解决不了另一层的拒绝？
- workflow 分支算不算深度？

## 心智模型

一句话：**深度是绝对量，容量是局部量，两者不相加。**

- 深度从根数起，持久 header 是单调 floor；`maxDepth` 是绝对上限。
- 横向各有各的池：continuable Activation、workflow FIFO 槽与 cap、owner job bucket、team 任务板上限（`maxTasks`）。
- 一个请求能不能起，取决于最先触发的那一层；没有全局公平调度器。

![资源预算与容量边界](./figures/resource-budgets.svg)

## 预算维度

| 维度 | 默认或来源 | 作用 | 触发后的语义 |
|------|------------|------|--------------|
| delegation depth | 工具行显式 `maxDepth`（含 `'provider-managed'`）优先；省略时读 Host 的 `subagent.maxDepth`（初始 1）；`0` 禁止委派 | 限制嵌套委派的纵向深度；**绝对量**，从根往下数 | `SubagentDepthError`，不把越界委派当成成功；`provider-managed` 时由 provider 自己的预算负责 |
| continuable capacity | `maxActiveSubagents` 默认 8，共享于不间断 continuable 链 | 限制同时驻留的 continuable Activation | `ACTIVATION_LIMIT_REACHED`，调用方需等待已有 child 结束或继续当前工作 |
| workflow concurrency | `maxConcurrentAgents` 默认按 `min(16, max(1, cores - 2))` 解析 | 限制一个 workflow 同时运行的 child agent 数 | 后续 `agent()` 按 FIFO slot 排队 |
| workflow total | `maxTotalAgents` 默认 1000 | 限制一个 workflow 已开始的 `agent()` 调用总数 | `AGENT_CAP` fatal，整个脚本失败 |
| workflow item | `maxItemsPerCall` 默认 4096 | 限制单次 `parallel` 或 `pipeline` 的项目数 | `ITEM_CAP` fatal，整个脚本失败 |
| jobs owner capacity | jobs-local 默认每个 exact owner 10 个 `running` 或 `stopping` job | 防止一个 owner 占满后台 job registry | `jobs.start()` 拒绝；需等待、完成或 kill 现有 job |
| Agent Teams | `maxTasks=256`、`defaultEnabled=false` | 限制单个 Team 任务板上的非删除任务数量（成员并发由 subagent ActivationPool 控制） | 超出任务上限时创建操作拒绝 |

这些数值是部署和 provider 组合的一部分，不应概括为整个 DSH 的全局公平调度器。Teams 的 `maxMembers`、`maxMessageBytes` 与 `disposalTimeoutMs` 配置已在统一入 subagent 树后移除；workflow 的配置也可以改变默认并发和总量。

## 深度是绝对量，不是每跳预算

![深度是绝对量：workflow 分支仍计入绝对深度](./figures/depth-is-absolute.svg)

`resolveChildDepth(parent, maxDepth)` 恒为 `delegationDepthOf(parent) + 1`；`delegationDepthOf` 取 `max(session.header.delegationDepth, options.subagentDepth)`——持久 header 是单调 floor，恢复出来的 child 不会被当成顶层（`packages/subagent/subagent/src/child-agent.ts:49`-`58`、`depth.ts:20`-`35`）。这带来三个直接后果：

1. **预算是“行上的上限”，不是“链上的分配”**：一条 `root → 命名 child → worker` 的链能到几层，取决于每一跳所在行的 `maxDepth` 与默认值；没有任何工件声明“这条链的总预算”。
2. **workflow 的 `agent()` 不收 `maxDepth`，但分支 child 仍然算深度**：分支的 parent 是 run 的 parent（`workflow-ptc/src/host.ts:210`），分支 child 是 parent+1；分支里再 spawn 继续 +1，撞的是同一个绝对上限。“没有闸”不等于“不计数”。
3. **team 成员直接走 subagent 创建链数**：开启 `team/mode` 后的成员就是标准 subagent 后代，深度从其创建者按绝对深度累加。

`maxDepth` 的取用顺序也按行：工具行显式值优先（含 `'provider-managed'`），省略时由 `resolveMaxDepth` 回退到服务默认 1；数值上限要求 provider 的 `depthLimit` 能力位，否则挂载即失败（`subagent/src/index.ts:239`-`245`；`tool-subagent/src/index.ts:70`-`79`、`:169`-`174`）。

## 深度不是横向容量

`maxDepth=1` 的含义是顶层 Agent 可以创建 depth-1 child，不能据此推出可以无限创建 child。continuable Activation 受共享容量 8 限制；workflow 受 FIFO concurrency、total cap 和 item cap 限制；jobs 受 exact-owner active bucket 限制。深度预算回答“能否再嵌套”，容量预算回答“当前能同时或累计保留多少工作”。

## Workflow：排队与 fatal cap 是两套机制

workflow runtime 在 `agent()` 开始时先检查 `maxTotalAgents`，递增 started 计数，再取得并发 slot。slot waiter 按 FIFO 顺序释放（`packages/workflow/workflow-ptc/src/runtime.ts`-`:180`）；排队调用仍算入已开始计数。`parallel()` 和 `pipeline()` 在进入前检查项目数量，超出 `maxItemsPerCall` 直接抛 `ITEM_CAP`（`:342`-`:347`）。

普通 child 失败和普通 stage/thunk 异常可以局部变成 `null`；错误选项、schema、cap 或基础设施错误保持 fatal。并发 slot 只控制运行时占用，不保证叶子模型结果可复现，也不保证跨 workflow 之间的公平顺序。

## Jobs：owner fence 与 owner capacity 不同

jobs-local 按 exact live owner 计数，只统计 `running` 与 `stopping`；默认上限是 10（`packages/jobs/jobs-local/src/index.ts`、`:220`-`225`）。owner fence 控制谁能读、停和接收通知，capacity 控制该 owner 可以同时占用多少 registry 记录。一个 job 进入 `stopping` 后仍占用容量，直到 producer 的 `done` 结算并释放资源。

jobs-local 的容量和记录是 process-local。进程重启不会恢复旧 registry、ring 或 cursor；不能把 capacity 统计误读成跨重启的持久配额。

## Agent Teams：任务板上限不是调度器

Teams 对非删除任务数量设硬上限（`maxTasks` 默认 256）。任务 readiness 会作为 `claim` 和带 owner 的 `reassign` 准入，但 readiness 不会自动启动 owner。write-scope overlap 只是 warning，不是锁；任务 completed 也不释放一个通用调度队列，因为系统没有由 ready 队列自动派工的中心 executor。成员并发与冷恢复容量直接受 `maxActiveSubagents` 等 subagent 运行时边界约束。

## 公平性边界

当前源码提供局部公平或隔离机制：workflow 自身的 FIFO slot、jobs 的 exact-owner bucket、teams 的任务板上限（`maxTasks`；Teams 本身不设成员数或单条消息字节上限）、continuable 的共享 Activation pool。它们不组成跨原语的全局 scheduler：没有一个组件按所有 Agent 的成本、优先级、token、wall-clock 或 job 类型计算全局配额。因此文档应使用“局部容量、队列顺序、owner fence”描述已实现保证，不应声称系统提供全局公平性或饥饿自由。

## 驾驶座检查顺序

遇到“为什么没有继续启动”时，按以下顺序检查：当前 delegation depth；continuable Activation 是否达到上限；workflow 是否在 FIFO slot 等待；workflow total/item cap 是否已触发；owner 的 running/stopping job 数；Team task 上限；最后检查 provider capability 和服务组合。不要只提高一个总预算来解决另一个层的拒绝。

## 常见误解

| 你以为 | 实际上 |
|---|---|
| `maxDepth` 是「每层还能分几份」 | 绝对上限，从根数起 |
| 调大 `maxDepth` 就能起更多 child | 横向受各层容量限制 |
| workflow 分支不占深度 | 分支 child = parent + 1；没有闸，但计数 |
| 系统有一个全局预算 | 没有；各层各自限制，最先触发的赢 |

## 源码入口

| 路径 | 关注点 |
|------|--------|
| `packages/subagent/subagent/src/index.ts:186`-`192` | `maxDepth` 与 continuable capacity 默认值 |
| `packages/subagent/subagent/src/child-agent.ts:49`-`58`、`src/depth.ts:20`-`35` | 绝对深度与单调 floor |
| `packages/subagent/subagent/src/index.ts:239`-`245` | `resolveMaxDepth`：显式值 / provider-managed / 服务默认 |
| `packages/subagent/tool-subagent/src/index.ts:70`-`79`、`:169`-`174` | `'provider-managed'` 语义与 `depthLimit` 挂载校验 |
| `packages/workflow/workflow-ptc/src/host.ts:203`-`218` | 分支 child 的 parent（无 maxDepth 字段） |
| `packages/workflow/workflow-ptc/src/index.ts:106`-`112` | workflow Config 默认限制 |
| `packages/workflow/workflow-ptc/src/runtime.ts` | FIFO concurrency slot 与 total cap |
| `packages/workflow/workflow-ptc/src/runtime.ts:342`-`347` | per-call item cap |
| `packages/jobs/jobs-local/src/index.ts`、`:220`-`225` | owner capacity 默认值与拒绝 |
| `packages/team/agent-team/src/index.ts:32`, `:49`-`52` | Team `maxTasks` 与 `defaultEnabled` 限制 |
| `packages/team/agent-team/src/task-board.ts:141`-`202` | ready 的 claim/reassign 准入 |
