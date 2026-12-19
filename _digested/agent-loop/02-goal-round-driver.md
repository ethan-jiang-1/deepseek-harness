# Goal Round Driver — 自动续轮的 loop engineering

> **为什么单独有这一页**：普通 loop 在一次回复没有 `toolCall` 时就停下，但真正麻烦的是「模型停了、目标还没完」：怎么安全地在进程空闲时自动排下一轮，同时防止用户突然插话、多条续轮消息撞车、或者宿主崩溃重启后把用户已经停下的目标又自动唤醒？这正是 `Goal Round Driver` 独立于 `agent-loop` 存在的原因。本页先把它的工作流和 `RoundAttempt` 状态机拆给你看，免得把「一轮预约（attempt）」和 session 层的 `assistant/attempt` 事件混为一谈。

## 源码核验入口

`packages/goal/goal-round-driver/src/index.ts`（driver 完整实现）、`packages/goal/goal-round-driver/src/prompt.ts`（round prompt）、`packages/goal/tool-goal/src/wrapup.ts`（terminal wrapup）、`packages/goal/tool-goal/src/authority.ts`（权限守卫）。

## 为什么这是 loop engineering

普通 Agent Loop 是 `while (hasToolCalls)`——模型调完工具、给出最终回复，就停了。但长期任务需要**跨越多次 turn 的持久推进**：本次模型只完成一部分，下次继续。Goal Round Driver 就是 DSH 里负责这个「继续」的组件。

效果：一次需求进去 → 模型创建 goal → 系统自动一轮又一轮直到完成。这就是 DSH 版本的 loop engineering。

## 一轮 goal round 的四段

1. **触发**：agent 回到 idle → `agent/status` 事件唤醒 driver；`requestDrive` 经串行队列进入 `drive()`。
2. **校验**：fiber 存活、agent 仍 idle、无 competing 消息、持久化检查点已刷、goal 为 active + armed、子代理已收敛、round 未达上限——任一不满足即静默返回；达上限则自动 block（`round-limit`）。
3. **注入**：构造下一条 round 消息（`<goal_round>` prompt，source 带 goalId/revision/round），`agent.followup()` 入列开新 turn；pre-step 上用预约（reservation）逐字段验证这条消息仍与 goal 匹配，验证失败作废重排。
4. **结算**：模型工作到 `update_goal complete/blocked`（经授权检查 + wrapup 收尾）或给出 final message；turn 结束回 idle，drive() 重查 goal——active+armed 就再来一轮，否则循环停止。

**attempt（`RoundAttempt`）是 driver 的轮次预约状态**（注意与 session 侧「一次模型请求尝试」的 `assistant/attempt` 事件同名不同义；`packages/goal/goal-round-driver/src/index.ts` 的 `RoundAttempt`）：它的 `phase` 只有三段单调推进——`queued`（已构造预约、消息入队）→ `claimed`（`agent/inbox/claimed` 刚认领）→ `admitted`（`session/event` `'user/message'` 真正落盘），外加两个正交的布尔旗标：`stale: boolean`（排队中遇到竞争 `next-turn` 插入、pre-step 验证失败或卸载时置 `true`）与 `cancelled: boolean`（`agent/inbox/discarded` 或 `claimed`/`admitted` 后 `turn/end { kind: 'aborted' }` 时置 `true`）。session-start 边会清空全部残留，让新会话不从上一会话的调度残留起步。

结束条件、并发安全、host pause 与 revision 栅栏见后两节；下面是带源码符号的完整流程树：

## 一轮完整的 goal round 生命周期（参考树）


```
goal round N
  │
  ├─ 1. agent 回到 idle（上一轮结束）
  │      │
  │      ├─ 触发 agent/status({ status: 'idle' }) 事件
  │      │   （ReactLoopAgent.status / setPhase，packages/core/agent-loop/src/agent.ts）
  │      │
  │      └─ goal-round-driver 的 agent/status 监听器收到通知
  │         （packages/goal/goal-round-driver/src/index.ts）
  │
  ├─ 2. requestDrive(state) 被调用
  │      │
  │      ├─ 串行：state.run 保证同一 agent 不会并发两个 drive 循环
  │      │   （if (state.run !== undefined) return）
  │      │
  │      └─ drive(state) 执行
  │
  ├─ 3. drive(state) 逐道检查
  │      │
  │      ├─ readyToDrive(state)？→ ctx.fiber.state === FiberState.ACTIVE、未 stopping、
  │      │   agent 仍存活、agent status === idle、无 competing 消息
  │      │   缺任一 → 直接 return 不做事
  │      │
  │      ├─ needsCheckpoint？→ 先刷 ctx.sessions.flush()，确保上一轮写完
  │      │
  │      ├─ attempt 未完成？→ 清理上一轮残留 attempt、设 needsCheckpoint 并重排
  │      │
  │      ├─ currentGoal(state) 满足 drivable(goal)（phase === 'active' && activation === 'armed'）？
  │      │   不是 → 直接 return
  │      │
  │      ├─ 有 subagents 服务？→ 先等子代理树在跑工作收敛
  │      │   （ctx.get('subagents').waitForTreeWork(agent)，packages/subagent/subagent/src/index.ts）
  │      │
  │      └─ roundsStarted < maxGoalRounds？
  │         已达上限 → ctx.goals.block(agent, ref, { code: 'round-limit' })
  │
  ├─ 4. 构造 round 消息
  │      │
  │      ├─ round = goal.roundsStarted + 1
  │      ├─ content = renderGoalRoundPrompt(goal, round)
  │      │   → 生成 <goal_round> XML 标签
  │      │   → 包含 objective、round 计数、指导语
  │      ├─ source = { kind: 'goal', goalId, revision, round }
  │      │   → 这个 source 标记很重要：pre-step 验证认它
  │      ├─ message = createUserMessage({ content, source })
  │      │
  │      └─ reservation = { round, messageId, phase: 'queued' }
  │
  ├─ 5. agent.followup(message) 入列
  │      │
  │      ├─ send('next-turn', true)
  │      │
  │      └─ wakeDriver() → 创建新 activity → kick() 循环启动
  │         （loop 侧在 ctx.agents.withInitiator(this, () => this.kick()) 内运行整段 activity，
  │          packages/core/agent-loop/src/agent.ts；driver 的调度任务本身则跑在
  │          ctx.agents.withoutInitiator(...) 内，packages/goal/goal-round-driver/src/index.ts）
  │
  ├─ 6. ReactLoopAgent.turn() 开始新 turn（packages/core/agent-loop/src/agent.ts）
  │      │
  │      ├─ turn/start 事件写入 session
  │      ├─ preStep('next-turn') → inbox.claim() 取出 round 消息
  │      │
  │      └─ agent/pre-step waterfall 启动
  │
  ├─ 7. goal-round-driver 的 agent/pre-step 拦截
  │      │
  │      ├─ 在消息列表中找到 source.kind === 'goal' 的那条
  │      ├─ validReservation() 验证：
  │      │   ├─ state.attempt.phase === 'claimed'（刚被 claim 的）
  │      │   ├─ !attempt.stale（未被标记为过期）
  │      │   ├─ sameQueued（内容和 source 与预约完全一致）
  │      │   ├─ goal 仍存在、id/revision 匹配、phase active、armed
  │      │   └─ source.round === goal.roundsStarted + 1
  │      │
  │      ├─ 验证失败 → attempt.stale = true 并作废（goal round 消息
  │      │   本身不退回 inbox，下轮重新构造；其他被一并 claim 的消息
  │      │   经 restoreOtherClaimed 退回 next-step）、
  │      │   requestDrive() 重新排程、pre-step 返回 reject
  │      │
  │      └─ 验证通过 → 调用 next() 让 step 继续（获准后附加 startsRequestSeries: true）
  │
  ├─ 8. 模型看到 <goal_round> prompt（packages/goal/goal-round-driver/src/prompt.ts）
  │      │
  │      ├─ "Objective: <目标>\nRound: N/M\n\nContinue working…"
  │      ├─ 模型开始工作：调工具、读文件、写代码
  │      ├─ step → 工具执行 → 下一 step → 直到模型决定：
  │      │
  │      ├─ 场景 A：模型调用 update_goal complete → 进入 wrapup
  │      ├─ 场景 B：模型调用 update_goal blocked → 进入 wrapup
  │      └─ 场景 C：模型没调 goal tool 直接 final message
  │
  ├─ 9. 场景 A/B：模型标记完成/阻塞（packages/goal/tool-goal/src/index.ts 的 update_goal execute）
  │      │
  │      ├─ completionAuthority() 检查（packages/goal/tool-goal/src/authority.ts）
  │      │   ├─ direct human input？→ 允许
  │      │   └─ goal round？→ 检查 isMatchingGoalRound
  │      │      → 当前 turn 中有带 correct goalId/revision/round 的 goal 消息
  │      │      → 允许
  │      │
  │      ├─ ctx.goals.complete() / block() 持久化 goal/change
  │      │
  │      └─ deferContext() 注入 <goal_complete> 或 <goal_blocked> wrapup
  │         （packages/goal/tool-goal/src/wrapup.ts 的 renderWrapupContext()）
  │         → "The goal is marked complete and this autonomous run is ending.
  │            Write the closing message to the user now… Do not call any
  │            more tools in this run."
  │         → 模型写关闭消息给用户，不再调工具
  │
  └─ 10. turn 结束，agent 回到 idle
         │
         ├─ 场景 A/B：goal 已经是 complete/blocked
         │   → drive() 检查 !drivable(goal) → 直接 return
         │   → 循环停止
         │
         └─ 场景 C：goal 还是 active + armed
            → drive() 正常推进下一轮
            → 循环继续：round N+1, N+2, … 直到达成
```

## 整个循环的结束条件

| 条件 | 谁触发 | 具体机制 | round-driver 反应 |
|------|--------|---------|-----------------|
| 模型 `update_goal complete` | 模型 tool | `goal/change` operation='complete'，phase→complete | `drive()` 检查 `!drivable(goal)` → return |
| 模型 `update_goal blocked` | 模型 tool | `goal/change` operation='blocked'，phase→blocked | 同上 |
| 达最大 round 上限 | driver 自动 | `drive()` 调用 `ctx.goals.block(agent, ref, { code: 'round-limit' })` | block 后不再续 |
| `max-tokens` turn 结束 | agent-loop | `session/event` 监听器遇 `turn/end` reason='max-tokens' → `disarm(state)` | disarm 后 `activation !== 'armed'` → 无 round |
| 人插入新消息 | 用户 | `agent/inbox/inserted` 监听器置 `competingQueued = true` | `readyToDrive()` 检查 `!state.competingQueued` → 不推进 |
| 人 `/goal clear` | human 命令 | `goal/change` operation='clear'，goal 被清除 | `currentGoal()` 返回 undefined → return |
| goal pause/disarm | 各种路径 | `goal/change` phase→paused 或 activation→disarmed | `drivable(goal)` 检查不通过；host pause 还会中止在跑的 turn（见下节） |
| pre-step 验证失败 | driver 主动 | `agent/pre-step` 下游返回 reject 时调用 `ctx.goals.block()` code='prompt-rejected' | block 后不再续 |

## 并发安全

同一 agent 不会有两个并发的 drive 循环（`requestDrive()`）：

```ts
if (state.run !== undefined) return
```

一个 drive 循环从 `requestDrive()` 串行执行到条件不再满足。idle 事件触发 `requestDrive()`，但如果在 `drive()` 执行期间又来了一个 idle 事件，`state.requested = true` 只标一次，当前 drive 循环结束后自动重来：

```ts
while (state.requested && !state.stopping) {
  state.requested = false
  await drive(state)
}
```

多种事件都能触发 `requestDrive()`：`agent/status` idle、`goal/changed`、pre-step 验证失败后重新排程。但它们都走同一条串行队列。

`requestDrive()` 把整个 `while` 循环包进 `ctx.agents.withoutInitiator(...)`：driver 的调度任务不属于任何 agent 的因果边界，所以 host 侧的 pause 判定（下一节）不会把这个后台任务误认成模型自己的 turn。

## host pause 与 revision 栅栏

`goal/changed` 监听器（`packages/goal/goal-round-driver/src/index.ts`）解构 `change`，在一个事件里做三件事：

1. 置 `state.needsCheckpoint = true` 并 `requestDrive(state)`——所有 mutation 的共同反应。
2. 若 `change.operation === 'pause'` 且 agent 正在 `running`，且 `ctx.agents.currentInitiator() !== agent`，执行 `agent.cancel({ kind: 'user' }, { keepInbox: true })`。Web 按钮在 agent initiator 边界之外运行，所以 host 的 Pause 会**中止正在跑的 turn**；模型自己的 `update_goal pause` 在自身 turn 内运行（`currentInitiator() === agent`），正常跑完自己的 turn，不被中止。`keepInbox` 保留待处理输入。
3. 其它 mutation 只做 checkpoint 标记与重新排程。

idle 分支的 pause 竞态栅栏条件（`agent/status` 监听器）：仅在 `attempt` 满足 `(attempt.phase === 'queued' || attempt.phase === 'claimed' || attempt.cancelled)`、goal 仍为 `active + armed`，且**同时满足 `attempt.goalId === goal.id && attempt.revision === goal.revision`** 时才触发 `ctx.goals.pause(...)`。由于 resume 会递增 revision，「pause → 在被中止的 turn 收敛到 idle 之前立刻 resume」时旧 attempt 的 revision 不匹配，不会被误判再次 pause。`packages/goal/goal-round-driver/tests/goal-round-driver.spec.ts` 分别覆盖 host pause 中止（`"aborts an in-flight round when a host-initiated pause lands mid-step"`）、pause 后立即 resume（`"keeps a resumed goal running when the pause-turn has not yet converged"`）与 model pause 跑完自己的 turn（`"lets a model-initiated pause finish its own turn"`，断言 `turn/end` 含 `completed` 不含 `aborted`）。

## 持久化检查点

每一轮开始前，`drive()` 先经 `ctx.sessions.flush(agent.session)` 等持久化写完再发下一轮。这样可以保证：

- round 计数（`roundsStarted`）完全重建自 session log，不会漏 round 也不会计数超前
- 但注意：崩溃重启后 phase 重建为 active，而 activation 不持久化、重启即 disarmed——driver 要等 human re-arm 之后才会「从 round N 重来」（见 [`03-activity-vs-goal-boundaries.md`](./03-activity-vs-goal-boundaries.md) 与 [`figures/restart-rearm.svg`](./figures/restart-rearm.svg)）。re-arm 通道有两条：模型 `update_goal resume` 只对 `active·disarmed` 与 `blocked` 有效，若 goal 是 `paused` 则必须走 human 的 `/goal resume` 或 Web 恢复（`packages/goal/tool-goal/src/index.ts` 的 `update_goal` `execute`）
