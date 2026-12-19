# Background Jobs and Wall-Clock Schedules · 后台作业与时钟平面

> 本页回答：JobRegistry 这个后台作业平台给了什么保证（id、隔离、结算、通知）？谁是 producer？"何时转后台"的官方边界？schedule 的时序语义与交付形态？工具描述里的跟踪纪律（不忙轮询、收尾前收集）见 [`selection/01`](../primitive-selection/01-per-primitive-usage-sentences-from-tool-descriptions.md)；workflow 与 subagent 两个 producer 的接入细节见 [`01`](./01-scripted-workflow-and-sandboxed-fan-out.md) 与 [`02`](./02-bounded-delegation-with-fresh-and-forked-subagents.md)。

> 源码核验入口：`packages/jobs/jobs/`（`README.md`/`src/index.ts`）、`packages/jobs/jobs-local/`、`packages/jobs/tool-jobs/src/index.ts` 与 `README.md`、`packages/shell/tool-bash/src/index.ts`、`packages/schedule/schedule/`（`README.md`）、`packages/schedule/tool-schedule/src/index.ts`、`packages/schedule/README.md`、`packages/util/official-bundles/src/bundles.ts`、`packages/bundle/web-app/cordis.patch.yml`。

## 读完你能回答

- job 的 id、owner、通知各自保证什么，谁才有权读和停？
- first-wins 结算与 `awaited` 解决的是哪一个重复问题？
- schedule 到期后到底发生了什么，它和 job 差在哪？

## 心智模型

一句话：**jobs 是一个平面，不是执行器。**

- 干活的是 producer（`bash`、`pwsh`、workflow），registry 管生命周期与观察：注册、投影、输出环、结算、通知。
- owner 围栏是**授权不是保密**：id 可见，但别的 agent 读不到也停不了；它防误操作与越权，不防看见。
- 通知会打断你，超时不会：`job_output` 超时返回 `[status: running]`，job 还活着。

## 为什么是这个形状：设计考量

**为什么是抽象平台合同而不是各工具自己做后台**：没有统一 JobRegistry，每个工具（bash、pwsh、workflow、terminal）都要自己解决「agent 继续干活时工作挂着、完成了怎么通知、谁有权读停」——四套实现、四种通知语义、四种隔离规则。DSH 把它抽成一个**合同与实现分包**的抽象服务：直接加载 `JobRegistry` 实现类即 throw（组合配错在装载时就失败，而不是运行时静默缺功能）；一个进程一个 registry、owner 相对应答；注册的 job **活得比 producer 和 controller 的 fiber 都长**（`packages/jobs/jobs/README.md` 设计哲学节）。「owner 围栏是授权不是保密」是个精确的取舍声明：id 可见（`<kind>-<16 位 hex>`）但不承载权限，边界仍是权限检查而不是隐藏——它防的是**误操作与越权**，不防偷窥。schedule 的交付形态同样是考量结果：提醒**作为原会话里的普通 follow-up message** 交付（不是邮件/短信/推送）——提醒的价值在于带着会话上下文回来继续干活，而不是把你拉走；交付只在 Session 确认 `session/flush` 后 commit——**正确性优先于恰好一次**：崩溃后宁可重投一次，也不交付一个没落盘的提醒。

![一次后台作业的生命周期：注册、运行、结算、通知，以及 kill 与 owner 围栏](./figures/jobs-lifecycle.svg)

## JobRegistry：后台作业的平台合同

jobs 不是某个工具的私有功能，而是一个**抽象服务合同**（`packages/jobs/jobs/README.md:12`）：`JobRegistry` 是抽象 Cordis 服务，直接加载实现类即 throw（组合配错在装载时就失败）；`jobs-local` 是 shipped 的进程内实现——**job 随 harness 进程死亡，跨重启的持久执行需要别的后端实现同一合同**（`packages/jobs/jobs-local/README.md:32`）。

一个 job 给你什么（`packages/jobs/jobs/README.md:30`-`34`）：

- **稳定 id** `<kind>-<16 位 hex>`（如 `bash-3f9c1a7e2b4d6f80`），producer 注册时给 kind + 一行 label；
- **状态投影**：`running` → `stopping` → 终态 `completed`/`killed`/`failed`，每次读都是新鲜投影；
- **结算经事件流播报**，`tool-jobs` 把它变成会话内通知——不需要轮询；
- **有界输出**：producer 可选字节上限，模型侧每次完整读取或通知都有界。

**owner 隔离是授权不是保密**（`packages/jobs/jobs/README.md:38`-`40`）：job 属于启动它的 agent session，别的 agent 不能读不能停；id 可见但不承载权限，围栏的意义在授权。无 owner 的 job 对任何 caller 开放、活到 service dispose。

**first-wins 结算 + `awaited` 防重播**（`packages/jobs/jobs/README.md:74`）：一个终局记录、释放全部 waiter、再一轮 contained 事件投递；`settled` 事件报告它是否释放了一个 live `wait`（`awaited`）——所以 `tool-jobs` **从不播报一个等待者已经收集过的完成**（无论是 `job_output` 的 wait 还是 shell 工具等自己前台命令的 wait）。

**输出环的两个受众**（`packages/jobs/jobs/README.md:34`）：producer 用 pull sources（registry 按自己节奏泵的非消费 offset 读者）或经 `JobHandle` 推块，都落进有界 ring——**`stdout`/`stderr` 块进模型，`log` 块只进观察者**（这就是 workflow mirror 的 log 通道不进 `job_output` 渲染的平台根源，[`01`](./01-scripted-workflow-and-sandboxed-fan-out.md)）。观察者按绝对字节偏移读留存块、推进有信号；`readAt` 不消费任何东西、对模型不可见；`updateProgress` 把活进度行发布进每个投影直到结算。

**归档联动**（`packages/jobs/jobs/README.md:91`）：`workspace/session-activity` 把该 Session 拥有的 running/stopping job 报成 `job` 家族；`workspace/session-stop` 以 reason `session archived` 逐个 kill（一个 producer 取消时抛错只记日志，其余 job 继续停）；无主 job 永不为某个 Session 报告或停止。

## Shipped producer 与 controller 要求

| producer | job kind | 接入点 |
|----------|----------|--------|
| bash | `bash`（`packages/shell/tool-bash/src/index.ts`；后台启动 `:509` 返回 `{kind:'background', jobId}`） | `run_in_background` 参数 |
| pwsh | 同构（`packages/shell/tool-pwsh/src/index.ts:44` 的 `JobKindMap`） | 同上 |
| subagent | — | **不再是 job producer**：统一 activation 生命周期后，每次委派立即返回 child id，前台 run 与 jobs 的 `jobs.start({kind:'subagent'})` 分支已移除（[`02`](./02-bounded-delegation-with-fresh-and-forked-subagents.md)）；要后台化请用 `job_*` 之外的 delegation 语义 |
| workflow | `workflow`（[`01`](./01-scripted-workflow-and-sandboxed-fan-out.md)：`JobKindMap` 声明合并 + mirror 写 ring） | `run_in_background` 参数 |
| terminal | `pty-send`（服务与后端位于 `packages/terminal/` 组，模型工具与后台发送在 `packages/experimental/tool-terminal/src/index.ts` 的 `execute`，随可选 `terminal-bundle` 挂载） | `run_in_background` 参数 |

kind 都经 `JobKindMap` **声明合并**注册——加一个 producer 不改 registry。上表列出当前四类 shipped producer（bash / pwsh / workflow / terminal）；subagent 已退出 jobs 平面，其结算通知走 subagent 自己的通道，不借 jobs 通知模板。其他插件也可以通过同一声明合并与 `jobs.start()` 接入。**controller 是启动的闸门**（`packages/jobs/jobs/README.md:40`-`42`）：producer 只能在"有服务该 owner 的 controller 在场"时启动（加载 `tool-jobs` 即挂上一个）；没有 controller 的组合 `start()` 直接失败并**点名缺失的组件**——绝不启动一个 agent 永远收不回也停不掉的工作。

**可写接口**（`packages/jobs/tool-jobs/src/index.ts:438`-`575`）：`{"job_id": "workflow-3f9c1a7e2b4d6f80", "wait": true, "timeout_ms": 60000}`（`job_output`；流式 job 返回自上次读取的增量，`wait` 超时返回 `[status: running]` 不算失败）；`{"job_id": "bash-2a7e4c9d1b6f8035", "reason": "不再需要"}`（`job_kill`）；`job_list` 无参数。**通知模板**：`background job <id> (<kind>: <label>) finished [status: …]. Read its output with job_output.`。

## 通知经济学：完成什么时候打断你

`tool-jobs` 的投递策略（`packages/jobs/tool-jobs/README.md:40`-`42`、`:55`-`57`）：

| owner 状态 | 投递方式 | 效果 |
|-----------|---------|------|
| busy（turn 进行中） | 注入**下一个 step** | **inbox 持有通知时 turn 无法关闭——多个 job 同时结算只花一个 step，而不是每个一个 turn** |
| idle | 唤醒一个 follow-up turn | 未领取的通知 = 模型永远不会知道的完成，必须开 turn |

三种不播报：`awaited`（等待者已收集）、模型自己 `job_kill` 过的、owner/service teardown 造成的（没人读）。

**`maxConsecutiveWakes` 界定自激链**（`packages/jobs/tool-jobs/README.md:42`）：醒来的 turn 可能启动那个"完成时会再唤醒它"的 job——每个 owner 被唤醒这么多次后，后续通知降级为注入；**领取任何用户消息即恢复预算**；默认无上限。超过上限的通知静默等待下一次用户输入——依赖唤醒完成工作的会话会停在预算处。`completionDelivery: 'quiet'` 让 idle owner 也走注入通道（确定性 transcript 需要）。`waitTimeoutMs` 默认 30,000 ms；模型提供的 `timeout_ms` 由 `maxWaitTimeoutMs` 限制，该配置默认 600,000 ms（`packages/jobs/tool-jobs/src/index.ts:42`-`:46`、`:60`-`:61`、`:192`-`:202`）。超时的 wait 返回 `[status: running]` 且 job 活着——**超时不是失败**。

## schedule：wall-clock 时间平面

形态与持久性（`packages/schedule/schedule/README.md:12`、`packages/schedule/README.md:12`）：

- due task = **目标会话里的普通 follow-up message**——不是邮件、短信、推送；可投递到当前会话（`this_session` / `session`）、首次投递时创建并复用的会话（`new_once`），或每次投递新建独立会话（`new`）；
- 任务**跨 Host 重启保留**；**到期交付时 Host 会冷恢复或按目标创建对应 Session**；一次交付只在 Session 确认 `session/flush` 后才 commit——这就是工具描述里 "Delivery can repeat after a crash." 的根源（崩溃后重投）；
- catch-up 规则：recurring 任务停机后**只交付最新一次错过的发生**。

模型侧工具与服务层时序（`packages/schedule/tool-schedule/src/index.ts`、`packages/schedule/schedule/README.md`）：

- 模型侧注册四个工具：`schedule_create`、`schedule_list`、`schedule_view`、`schedule_edit`（并共享 `tool:schedule` 提示段，要求仅在用户明确要求时创建或修改）；
- `schedule_create` 仅接收 RFC 5545 子集 `rrule`（一行 `DTSTART` + `\n` + 一行 `RRULE`，含 `Z` 或 `TZID` IANA 时区；单次提醒用 `RRULE:FREQ=DAILY;COUNT=1`）与投递目标 `target`（`this_session` / `new_once` / `new`）；Host 服务层 `ctx.schedule.create` 与持久化存储同时保留全部七种 timing kind（`after`/`at`/`every`/`daily`/`weekly`/`cron`/`rrule`），Web Custom 编辑器同时接受五字段 Cron 与 RRULE；

```json
{"title":"Deploy check","prompt":"Check the deployment.","rrule":"DTSTART;TZID=Asia/Shanghai:20990101T090000\nRRULE:FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR","target":"new_once"}
```

- `schedule_edit` 通过 `action: "update" | "delete"` 与可选 `expectedUpdatedAt` 乐观锁更新、暂停/恢复或删除任务（并发冲突返回 `schedule_conflict` 而不覆写）；等价编辑保留既有发生时刻；DST 规则为跳过不存在的本地时刻、重叠时刻取更早且仅执行一次；`title` 必填（trim 后非空、≤120 字符）。

归属与操作边界（`packages/schedule/schedule/README.md`、`packages/schedule/tool-schedule/src/index.ts`）：任务属于 Host 而非单个 Session（`schedule_list` 列出全 Host 任务，可按 `active` 过滤与分页；`schedule_view` / `schedule_list` **不激活任何 Agent、不读 Session 日志**）；模型工具层拒绝 delegated subagent 调用（`delegationDepthOf(agent) > 0` 返回 `subagent_session`）；显式删除 = 停未来交付 + 删任务行 + 删交付记录，**已进队列的消息不撤回**。

**与 Session 归档互锁**（`packages/schedule/schedule/README.md:185`）：有 active 任务指向某 `session` 或已预留 `new_once` 目标时，该 Session 的归档会报告并受准入约束；选择停止 = 批量删除指向该 Session 的 active 任务，unarchive 不复活它们。

**启用面**（`packages/schedule/schedule/README.md`、`packages/bundle/web-app/cordis.patch.yml` 的 `id: schedule` 与 `id: ui-schedule`）：schedule 服务与 UI **直接进 Web 组合**（历史 `experimental/schedule-bundle` 已列入 `RETIRED_BUNDLES`），模型侧 `tool-schedule` 由 `standard`/`cordis`/`ptc` 等 Web preset 挂载；`Config` 里 `deliveryHistoryDays` 默认 30、`deliveryHistoryRecords` 默认 200、`newSessionIntervalSeconds` 默认 60；**headless/SDK-only 组合不能单独挂 schedule**——交付依赖 Host Session 解析/创建提供方与 Session 持久化后端。

## jobs 与 schedule 与 goal：三个正交平面

| 平面 | 驱动 | 注入通道 |
|------|------|---------|
| jobs（执行平面） | 工作完成时 | 完成通知（busy→step 注入 / idle→唤醒 turn） |
| schedule（时间平面） | wall-clock 到期 | Host 冷恢复 Session 后的 follow-up message |
| goal（目标平面） | objective + idle | Round Driver 的 `<goal_round>` prompt（[`04`](./04-cross-round-goals-and-the-round-driver.md)） |

三条注入通道互相独立：一个 goal round 里可以收 job 完成通知（step 注入不开新 turn），一个 schedule 到期可以唤醒一个 goal 活跃中的 idle agent。官方对「goal vs schedule 怎么选」没有明文路由（[`selection/01`](../primitive-selection/01-per-primitive-usage-sentences-from-tool-descriptions.md) 矛盾与空白第 5 条）——实操判据：**持续推进到完成用 goal，固定时刻提醒用 schedule**，两者可并存于同一 Session。

## 常见误解

| 你以为 | 实际上 |
|---|---|
| jobs 会替你执行工作 | 它只是注册表与观察面；干活的是 producer |
| job 会活过 harness 进程 | 进程内注册表，随进程结束；只有已经写进 Session 的事件还在 |
| job 的所有输出模型都能看到 | `stdout`/`stderr` 块进模型，`log` 块只进观察者 |
| `job_output` 超时说明失败了 | 返回 `[status: running]`，job 仍在跑；超时不是失败 |
| schedule 是调度器 | 它只在到点时投一条 follow-up 消息回原会话；工作仍然要在会话里发生 |

## 源码入口

| 路径 | 一句话 |
|------|--------|
| `packages/jobs/jobs/README.md` | 平台合同全景：id/owner/first-wins/ring/归档联动 |
| `packages/jobs/jobs/src/index.ts` | 抽象 `JobRegistry` 服务 |
| `packages/jobs/tool-jobs/README.md:40`-`57` | 通知经济学、maxConsecutiveWakes、wait clamp、配置表 |
| `packages/jobs/tool-jobs/src/index.ts:316`-`320` | `tool:jobs` 跟踪纪律 prompt 节 |
| `packages/shell/tool-bash/src/index.ts`、`:509` | bash producer：kind 'bash' 与后台启动 |
| `packages/schedule/schedule/README.md` | 七种服务层 timing / 投递目标 / 归档互锁 / 启用面 |
| `packages/schedule/tool-schedule/src/index.ts` | 四个模型工具（`schedule_create` / `schedule_list` / `schedule_view` / `schedule_edit`）、`rrule` 与 `target` 参数、`tool:schedule` 提示段 |
| `packages/schedule/README.md:12` | 「ordinary follow-up messages in their target Session, not email, SMS, or push notifications」形态边界 |
| `packages/util/official-bundles/src/bundles.ts` | `OPTIONAL_BUNDLES` 与 `RETIRED_BUNDLES`（schedule 已改为直接进 Web 组合） |
